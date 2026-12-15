package server

import (
	"comms/auth"
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"comms/storage"
	"context"
	"crypto/rand"
	"encoding/hex"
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

// DispatchFunc handles authenticated HKC1 opcodes (0x01xx - 0x05xx).
type DispatchFunc func(ctx context.Context, c *hub.Client, f protocol.Frame, sendFrame func(protocol.Frame) error) (protocol.Frame, bool, error)

// TCPServerOptions supplies optional SQLite directory, sync, and service dispatch hooks.
type TCPServerOptions struct {
	DB              *storage.DB
	OnCacheMissSync func(context.Context) error
	OnAuthenticated func(ctx context.Context, c *hub.Client)
	OnDisconnected  func(sessionID string)
	Dispatch        DispatchFunc
}

// TCPServer serves the HKC1 length-prefixed binary protocol over raw TCP.
type TCPServer struct {
	cfg      config.Config
	hub      *hub.Hub
	opts     TCPServerOptions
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
	Name       string   `json:"name,omitempty"`
	Roles      []string `json:"roles"`
	SID        string   `json:"sid"`
	ServerTime string   `json:"server_time"`
}

// StartTCP binds and starts accepting HKC1 TCP connections.
func StartTCP(ctx context.Context, cfg config.Config, h *hub.Hub, opts ...TCPServerOptions) (*TCPServer, error) {
	ln, err := net.Listen("tcp", cfg.TCPAddr)
	if err != nil {
		return nil, fmt.Errorf("server: listen tcp %s: %w", cfg.TCPAddr, err)
	}

	var resolvedOpts TCPServerOptions
	if len(opts) > 0 {
		resolvedOpts = opts[0]
	}

	s := &TCPServer{
		cfg:      cfg,
		hub:      h,
		opts:     resolvedOpts,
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
			if s.opts.OnDisconnected != nil {
				s.opts.OnDisconnected(client.SessionID)
			}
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

			userID, userName, roles, errCode, err := s.authenticateToken(ctx, req.Token)
			if err != nil {
				errFrame, _ := protocol.NewJSONFrame(protocol.OpAuthErr, protocol.FlagResponse|protocol.FlagError, frame.RequestID, protocol.ErrorPayload{
					Code:    errCode,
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
			client.Name = userName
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
			if s.opts.OnAuthenticated != nil {
				s.opts.OnAuthenticated(ctx, client)
			}
			okFrame, _ := protocol.NewJSONFrame(protocol.OpAuthOK, protocol.FlagResponse, frame.RequestID, AuthOKResponse{
				SessionID:  sessionID,
				UserID:     userID,
				Name:       userName,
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
			if s.opts.Dispatch == nil {
				queueDirect(protocol.NewErrorFrame(frame.RequestID, "not_implemented_phase_1", fmt.Sprintf("opcode 0x%04X has no dispatcher", frame.Opcode)))
				continue
			}
			reply, hasReply, dispErr := s.opts.Dispatch(ctx, client, frame, func(extra protocol.Frame) error {
				queueDirect(extra)
				return nil
			})
			if dispErr != nil {
				type coded interface{ Error() string }
				code, msg := "internal_error", dispErr.Error()
				if idx := strings.Index(msg, ": "); idx > 0 {
					code = msg[:idx]
					msg = msg[idx+2:]
				}
				queueDirect(protocol.NewErrorFrame(frame.RequestID, code, msg))
				continue
			}
			if hasReply {
				queueDirect(reply)
			}
		}
	}
}

func (s *TCPServer) authenticateToken(ctx context.Context, token string) (int64, string, []string, string, error) {
	token = strings.TrimSpace(token)
	if token == "" {
		return 0, "", nil, "invalid_token", errors.New("empty token")
	}

	// Standalone Phase 1 dev token format ("dev:<user_id>:<role1,role2>") when JWT_SECRET is unset.
	if s.cfg.JWTSecret == "" && strings.HasPrefix(token, "dev:") {
		parts := strings.Split(token, ":")
		if len(parts) < 2 {
			return 0, "", nil, "invalid_token", errors.New("invalid dev token format")
		}
		uid, err := strconv.ParseInt(parts[1], 10, 64)
		if err != nil || uid <= 0 {
			return 0, "", nil, "invalid_token", errors.New("invalid dev user id")
		}
		var roles []string
		if len(parts) >= 3 && parts[2] != "" {
			roles = strings.Split(parts[2], ",")
		} else {
			roles = []string{"student"}
		}
		return uid, "", roles, "", nil
	}

	if s.cfg.JWTSecret == "" {
		return 0, "", nil, "invalid_token", errors.New("JWT_SECRET not configured")
	}
	claims, err := auth.VerifyHS256(token, s.cfg.JWTSecret)
	if err != nil {
		code := "invalid_token"
		if errors.Is(err, auth.ErrTokenExpired) {
			code = "expired_token"
		}
		return 0, "", nil, code, err
	}

	if s.opts.DB == nil {
		return claims.Sub, "", claims.Roles, "", nil
	}

	scope, err := auth.LoadScope(ctx, s.opts.DB.ReadQ, claims.Sub)
	if errors.Is(err, auth.ErrUserNotFound) && s.opts.OnCacheMissSync != nil {
		if syncErr := s.opts.OnCacheMissSync(ctx); syncErr == nil {
			scope, err = auth.LoadScope(ctx, s.opts.DB.ReadQ, claims.Sub)
		}
	}
	if err != nil {
		if errors.Is(err, auth.ErrUserInactive) {
			return 0, "", nil, "account_inactive", err
		}
		return 0, "", nil, "user_not_found", err
	}

	return scope.UserID, scope.Name, scope.Roles, "", nil
}

func randomHex(numBytes int) string {
	b := make([]byte, numBytes)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
