package server

import (
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"
)

// TCPServer serves the HKC1 length-prefixed binary protocol over raw TCP.
type TCPServer struct {
	cfg      config.Config
	hub      *hub.Hub
	listener net.Listener

	mu    sync.Mutex
	conns map[net.Conn]struct{}
	wg    sync.WaitGroup
}

// AuthHelloRequest is sent by clients on OpAuthHello.
type AuthHelloRequest struct {
	Token      string `json:"token"`
	ClientType string `json:"client_type"`
}

// AuthOKResponse is returned on OpAuthOK.
type AuthOKResponse struct {
	SessionID  string   `json:"session_id"`
	UserID     int64    `json:"user_id"`
	Roles      []string `json:"roles"`
	SID        string   `json:"sid"`
	ServerTime string   `json:"server_time"`
}

// StartTCP binds and starts accepting HKC1 TCP connections.
func StartTCP(ctx context.Context, cfg config.Config, h *hub.Hub) (*TCPServer, error) {
	ln, err := net.Listen("tcp", cfg.TCPAddr)
	if err != nil {
		return nil, fmt.Errorf("server: listen tcp %s: %w", cfg.TCPAddr, err)
	}

	s := &TCPServer{
		cfg:      cfg,
		hub:      h,
		listener: ln,
		conns:    make(map[net.Conn]struct{}),
	}

	s.wg.Add(1)
	go s.acceptLoop(ctx)
	return s, nil
}

// Addr returns the bound listener address.
func (s *TCPServer) Addr() net.Addr {
	return s.listener.Addr()
}

// Shutdown stops accepting new connections and closes active ones.
func (s *TCPServer) Shutdown() error {
	err := s.listener.Close()

	s.mu.Lock()
	for c := range s.conns {
		_ = c.Close()
	}
	s.mu.Unlock()

	s.wg.Wait()
	return err
}

func (s *TCPServer) acceptLoop(ctx context.Context) {
	defer s.wg.Done()
	for {
		conn, err := s.listener.Accept()
		if err != nil {
			if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
				return
			}
			log.Printf("[tcp] accept error: %v", err)
			continue
		}

		s.trackConn(conn, true)
		s.wg.Add(1)
		go func(c net.Conn) {
			defer s.wg.Done()
			defer s.trackConn(c, false)
			s.handleConn(ctx, c)
		}(conn)
	}
}

func (s *TCPServer) trackConn(c net.Conn, add bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if add {
		s.conns[c] = struct{}{}
	} else {
		delete(s.conns, c)
	}
}

func (s *TCPServer) handleConn(ctx context.Context, conn net.Conn) {
	defer func() { _ = conn.Close() }()

	var (
		client    *hub.Client
		writerWg  sync.WaitGroup
		sendQueue = make(chan protocol.Frame, 64)
		done      = make(chan struct{})
	)
	defer func() {
		close(done)
		if client != nil {
			s.hub.Unregister(client.SessionID)
		}
		writerWg.Wait()
	}()

	// Dedicated writer goroutine so Hub broadcasts and responses serialize cleanly on conn.
	writerWg.Add(1)
	go func() {
		defer writerWg.Done()
		for {
			select {
			case <-done:
				return
			case <-ctx.Done():
				return
			case f, ok := <-sendQueue:
				if !ok {
					return
				}
				if err := protocol.WriteFrame(conn, f); err != nil {
					return
				}
			}
		}
	}()

	queueDirect := func(f protocol.Frame) {
		select {
		case sendQueue <- f:
		case <-done:
		case <-ctx.Done():
		}
	}

	for {
		frame, err := protocol.ReadFrame(conn)
		if err != nil {
			if !errors.Is(err, io.EOF) && !errors.Is(err, net.ErrClosed) && ctx.Err() == nil {
				log.Printf("[tcp] read frame (%s): %v", conn.RemoteAddr(), err)
			}
			return
		}

		if client != nil {
			client.Touch()
		}

		switch frame.Opcode {
		case protocol.OpPing:
			resp, _ := protocol.NewJSONFrame(protocol.OpPong, protocol.FlagResponse, frame.RequestID, map[string]string{
				"server_time": time.Now().UTC().Format(time.RFC3339),
			})
			queueDirect(resp)

		case protocol.OpAuthHello:
			if client != nil {
				queueDirect(protocol.NewErrorFrame(frame.RequestID, "already_authenticated", "session already authenticated"))
				continue
			}
			req, err := protocol.DecodeJSON[AuthHelloRequest](frame)
			if err != nil {
				errFrame, _ := protocol.NewJSONFrame(protocol.OpAuthErr, protocol.FlagResponse|protocol.FlagError, frame.RequestID, protocol.ErrorPayload{
					Code:    "invalid_payload",
					Message: "invalid auth hello JSON",
				})
				queueDirect(errFrame)
				continue
			}

			userID, roles, err := s.authenticateToken(req.Token)
			if err != nil {
				errFrame, _ := protocol.NewJSONFrame(protocol.OpAuthErr, protocol.FlagResponse|protocol.FlagError, frame.RequestID, protocol.ErrorPayload{
					Code:    "invalid_token",
					Message: err.Error(),
				})
				queueDirect(errFrame)
				continue
			}

			sessionID := randomHex(16)
			udpSID := randomHex(8)
			clientType := strings.TrimSpace(req.ClientType)
			if clientType == "" {
				clientType = "unknown"
			}

			client = hub.NewClient(sessionID, userID, roles, clientType, udpSID, conn.RemoteAddr().String(), func() {
				_ = conn.Close()
			})
			// Forward Hub Send channel into this connection's writer queue.
			go func(c *hub.Client) {
				for {
					select {
					case <-done:
						return
					case <-ctx.Done():
						return
					case msg := <-c.Send:
						queueDirect(msg)
					}
				}
			}(client)

			s.hub.Register(client)
			okFrame, _ := protocol.NewJSONFrame(protocol.OpAuthOK, protocol.FlagResponse, frame.RequestID, AuthOKResponse{
				SessionID:  sessionID,
				UserID:     userID,
				Roles:      roles,
				SID:        udpSID,
				ServerTime: time.Now().UTC().Format(time.RFC3339),
			})
			queueDirect(okFrame)

		case protocol.OpLogout:
			ack, _ := protocol.NewJSONFrame(protocol.OpAuthOK, protocol.FlagResponse, frame.RequestID, map[string]bool{"logged_out": true})
			_ = protocol.WriteFrame(conn, ack)
			return

		default:
			if client == nil {
				queueDirect(protocol.NewErrorFrame(frame.RequestID, "unauthenticated", "send AUTH_HELLO first"))
				continue
			}
			queueDirect(protocol.NewErrorFrame(frame.RequestID, "not_implemented_phase_1", fmt.Sprintf("opcode 0x%04X will be enabled in Phase 2/3", frame.Opcode)))
		}
	}
}

func (s *TCPServer) authenticateToken(token string) (int64, []string, error) {
	token = strings.TrimSpace(token)
	if token == "" {
		return 0, nil, errors.New("empty token")
	}

	// Standalone Phase 1 dev token format ("dev:<user_id>:<role1,role2>") when JWT_SECRET is unset.
	if s.cfg.JWTSecret == "" && strings.HasPrefix(token, "dev:") {
		parts := strings.Split(token, ":")
		if len(parts) < 2 {
			return 0, nil, errors.New("invalid dev token format")
		}
		uid, err := strconv.ParseInt(parts[1], 10, 64)
		if err != nil || uid <= 0 {
			return 0, nil, errors.New("invalid dev user id")
		}
		var roles []string
		if len(parts) >= 3 && parts[2] != "" {
			roles = strings.Split(parts[2], ",")
		} else {
			roles = []string{"student"}
		}
		return uid, roles, nil
	}

	if s.cfg.JWTSecret == "" {
		return 0, nil, errors.New("JWT_SECRET not configured")
	}
	return verifyHS256JWT(token, s.cfg.JWTSecret)
}

func verifyHS256JWT(token, secret string) (int64, []string, error) {
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return 0, nil, errors.New("malformed JWT")
	}

	signingInput := parts[0] + "." + parts[1]
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(signingInput))
	expectedSig := mac.Sum(nil)

	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil || !hmac.Equal(sig, expectedSig) {
		return 0, nil, errors.New("invalid JWT signature")
	}

	headerBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return 0, nil, errors.New("invalid JWT header")
	}
	var hdr struct {
		Alg string `json:"alg"`
	}
	if err := json.Unmarshal(headerBytes, &hdr); err != nil || hdr.Alg != "HS256" {
		return 0, nil, errors.New("unsupported JWT alg")
	}

	claimsBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return 0, nil, errors.New("invalid JWT claims")
	}
	var claims struct {
		Sub   int64    `json:"sub"`
		Exp   int64    `json:"exp"`
		Roles []string `json:"roles"`
	}
	if err := json.Unmarshal(claimsBytes, &claims); err != nil || claims.Sub <= 0 {
		return 0, nil, errors.New("invalid JWT subject")
	}
	if claims.Exp > 0 && time.Now().Unix() > claims.Exp {
		return 0, nil, errors.New("JWT expired")
	}
	return claims.Sub, claims.Roles, nil
}

func randomHex(numBytes int) string {
	b := make([]byte, numBytes)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
