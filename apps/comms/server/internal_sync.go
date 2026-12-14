package server

import (
	"bufio"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net"
	"sync"
)

// EventHandler processes a verified internal sync event pushed by Ruby apps/backend.
type EventHandler func(event string, payload json.RawMessage) error

// InternalSyncServer listens on a loopback TCP port for NDJSON domain events from Ruby.
type InternalSyncServer struct {
	listener net.Listener
	secret   string
	handler  EventHandler
	wg       sync.WaitGroup
}

type internalEventEnvelope struct {
	Secret  string          `json:"secret"`
	Event   string          `json:"event"`
	Payload json.RawMessage `json:"payload"`
}

// StartInternalSync binds a raw TCP listener for internal Ruby -> Go event pushes.
func StartInternalSync(ctx context.Context, addr, secret string, handler EventHandler) (*InternalSyncServer, error) {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return nil, fmt.Errorf("server: listen internal sync %s: %w", addr, err)
	}
	if handler == nil {
		handler = func(event string, _ json.RawMessage) error {
			log.Printf("[internal-sync] received event=%s", event)
			return nil
		}
	}

	s := &InternalSyncServer{
		listener: ln,
		secret:   secret,
		handler:  handler,
	}
	s.wg.Add(1)
	go s.acceptLoop(ctx)
	return s, nil
}

// Addr returns the bound listener address.
func (s *InternalSyncServer) Addr() net.Addr {
	return s.listener.Addr()
}

// Close closes the listener and waits for active connections to drain.
func (s *InternalSyncServer) Close() error {
	err := s.listener.Close()
	s.wg.Wait()
	return err
}

func (s *InternalSyncServer) acceptLoop(ctx context.Context) {
	defer s.wg.Done()
	for {
		conn, err := s.listener.Accept()
		if err != nil {
			if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
				return
			}
			log.Printf("[internal-sync] accept error: %v", err)
			continue
		}

		s.wg.Add(1)
		go func(c net.Conn) {
			defer s.wg.Done()
			defer func() { _ = c.Close() }()
			s.handleConn(c)
		}(conn)
	}
}

func (s *InternalSyncServer) handleConn(conn net.Conn) {
	scanner := bufio.NewScanner(conn)
	scanner.Buffer(make([]byte, 0, 64*1024), 1024*1024)

	for scanner.Scan() {
		line := scanner.Bytes()
		if len(line) == 0 {
			continue
		}
		var env internalEventEnvelope
		if err := json.Unmarshal(line, &env); err != nil {
			_, _ = conn.Write([]byte(`{"ok":false,"error":"invalid_json"}` + "\n"))
			continue
		}
		if subtle.ConstantTimeCompare([]byte(env.Secret), []byte(s.secret)) != 1 {
			_, _ = conn.Write([]byte(`{"ok":false,"error":"unauthorized"}` + "\n"))
			continue
		}
		if env.Event == "" {
			_, _ = conn.Write([]byte(`{"ok":false,"error":"missing_event"}` + "\n"))
			continue
		}
		if err := s.handler(env.Event, env.Payload); err != nil {
			resp, _ := json.Marshal(map[string]any{"ok": false, "error": err.Error()})
			_, _ = conn.Write(append(resp, '\n'))
			continue
		}
		_, _ = conn.Write([]byte(`{"ok":true}` + "\n"))
	}
}
