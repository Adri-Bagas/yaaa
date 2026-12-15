package server

import (
	"comms/hub"
	"comms/protocol"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net"
	"sync"
	"time"
)

// UDPServerOptions configures optional hooks for UDP datagram routing.
type UDPServerOptions struct {
	ResolveThreadRecipients func(ctx context.Context, threadID, senderUserID int64) []int64
}

// UDPServer handles optional unicast HKU1 datagrams (heartbeat & typing indicators).
type UDPServer struct {
	conn net.PacketConn
	hub  *hub.Hub
	opts UDPServerOptions
	wg   sync.WaitGroup
}

// StartUDP binds an IPv4 UDP socket on addr and begins processing HKU1 datagrams.
func StartUDP(ctx context.Context, addr string, h *hub.Hub, opts ...UDPServerOptions) (*UDPServer, error) {
	pc, err := net.ListenPacket("udp4", addr)
	if err != nil {
		return nil, fmt.Errorf("server: listen udp %s: %w", addr, err)
	}

	var opt UDPServerOptions
	if len(opts) > 0 {
		opt = opts[0]
	}

	s := &UDPServer{
		conn: pc,
		hub:  h,
		opts: opt,
	}
	s.wg.Add(1)
	go s.readLoop(ctx)
	return s, nil
}

// Addr returns the bound UDP socket address.
func (s *UDPServer) Addr() net.Addr {
	return s.conn.LocalAddr()
}

// Close closes the UDP socket and waits for the read loop to exit.
func (s *UDPServer) Close() error {
	err := s.conn.Close()
	s.wg.Wait()
	return err
}

func (s *UDPServer) readLoop(ctx context.Context) {
	defer s.wg.Done()
	buf := make([]byte, protocol.MaxUDPDatagram+64)

	for {
		n, addr, err := s.conn.ReadFrom(buf)
		if err != nil {
			if ctx.Err() != nil || errors.Is(err, net.ErrClosed) {
				return
			}
			log.Printf("[udp] read error: %v", err)
			continue
		}

		dg, err := protocol.DecodeDatagram(buf[:n])
		if err != nil {
			continue // Silently drop malformed UDP datagrams
		}

		switch dg.Opcode {
		case protocol.OpUDPHeartbeat:
			var hb protocol.UDPHeartbeatPayload
			if err := json.Unmarshal(dg.Payload, &hb); err != nil || hb.SID == "" {
				continue
			}
			client, ok := s.hub.TouchHeartbeat(hb.SID)
			if !ok {
				continue
			}
			client.SetUDPAddr(addr)

			ack, err := protocol.NewJSONDatagram(protocol.OpUDPAck, protocol.FlagResponse, map[string]any{
				"ok":          true,
				"server_time": time.Now().UTC().Format(time.RFC3339),
			})
			if err != nil {
				continue
			}
			if raw, err := protocol.EncodeDatagram(ack); err == nil {
				_, _ = s.conn.WriteTo(raw, addr)
			}

		case protocol.OpUDPTyping:
			var tp protocol.UDPTypingPayload
			if err := json.Unmarshal(dg.Payload, &tp); err != nil || tp.SID == "" {
				continue
			}
			client, ok := s.hub.LookupByUDPSID(tp.SID)
			if !ok {
				continue
			}
			client.Touch()
			client.SetUDPAddr(addr)

			if tp.Scope == "channel" && tp.ScopeID > 0 {
				if !s.hub.IsInChannel(client.SessionID, tp.ScopeID) {
					continue
				}
				payload := map[string]any{
					"scope":      "channel",
					"scope_id":   tp.ScopeID,
					"channel_id": tp.ScopeID,
					"user_id":    client.UserID,
					"typing":     tp.Typing,
				}
				if client.Name != "" {
					payload["name"] = client.Name
				}
				ev, err := protocol.NewJSONFrame(protocol.OpUDPTyping, protocol.FlagNone, 0, payload)
				if err == nil {
					s.hub.BroadcastChannel(tp.ScopeID, ev, client.SessionID)
				}
			} else if tp.Scope == "thread" && tp.ScopeID > 0 && s.opts.ResolveThreadRecipients != nil {
				payload := map[string]any{
					"scope":     "thread",
					"scope_id":  tp.ScopeID,
					"thread_id": tp.ScopeID,
					"user_id":   client.UserID,
					"typing":    tp.Typing,
				}
				if client.Name != "" {
					payload["name"] = client.Name
				}
				ev, err := protocol.NewJSONFrame(protocol.OpUDPTyping, protocol.FlagNone, 0, payload)
				if err == nil {
					for _, uid := range s.opts.ResolveThreadRecipients(ctx, tp.ScopeID, client.UserID) {
						s.hub.SendToUser(uid, ev)
					}
				}
			}
		}
	}
}
