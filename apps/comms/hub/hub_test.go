package hub

import (
	"comms/protocol"
	"fmt"
	"sync"
	"sync/atomic"
	"testing"
)

func TestHubMultiDeviceAndChannelFanOut(t *testing.T) {
	h := New()

	var closedCount atomic.Int32
	cDesktop := NewClient("sess-1", 41, []string{"student"}, "desktop", "udp-1", "192.168.1.11:50001", func() {
		closedCount.Add(1)
	})
	cMobile := NewClient("sess-2", 41, []string{"student"}, "android", "udp-2", "192.168.1.12:50002", func() {
		closedCount.Add(1)
	})
	cTeacher := NewClient("sess-3", 5, []string{"teacher"}, "desktop", "udp-3", "192.168.1.13:50003", nil)

	h.Register(cDesktop)
	h.Register(cMobile)
	h.Register(cTeacher)

	sessions, users := h.Stats()
	if sessions != 3 || users != 2 {
		t.Fatalf("unexpected stats: sessions=%d users=%d", sessions, users)
	}

	// User 41 receives on both Desktop and Mobile
	f := protocol.Frame{Opcode: protocol.OpNotifPush, RequestID: 0, Payload: []byte(`{"tier":1}`)}
	if sent := h.SendToUser(41, f); sent != 2 {
		t.Fatalf("expected 2 deliveries to user 41, got %d", sent)
	}

	// Channel broadcast excludes sender
	h.JoinChannel("sess-1", 7)
	h.JoinChannel("sess-2", 7)
	h.JoinChannel("sess-3", 7)
	msg := protocol.Frame{Opcode: protocol.OpChannelMsgEvent, Payload: []byte(`{"body":"halo"}`)}
	if sent := h.BroadcastChannel(7, msg, "sess-1"); sent != 2 {
		t.Fatalf("expected 2 channel fan-out deliveries, got %d", sent)
	}

	// UDP SID lookup & heartbeat
	if got, ok := h.TouchHeartbeat("udp-2"); !ok || got.SessionID != "sess-2" {
		t.Fatalf("TouchHeartbeat failed: ok=%v got=%v", ok, got)
	}
	if _, ok := h.LookupByUDPSID("missing"); ok {
		t.Fatal("expected missing UDP SID lookup to fail")
	}

	// DisconnectUser closes all devices of user 41
	if n := h.DisconnectUser(41); n != 2 {
		t.Fatalf("expected 2 disconnected sessions, got %d", n)
	}
	if closedCount.Load() != 2 {
		t.Fatalf("expected 2 close callbacks, got %d", closedCount.Load())
	}

	sessions, users = h.Stats()
	if sessions != 1 || users != 1 {
		t.Fatalf("unexpected stats after disconnect: sessions=%d users=%d", sessions, users)
	}
}

func TestHubConcurrencyRace(t *testing.T) {
	h := New()
	var wg sync.WaitGroup

	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func(idx int) {
			defer wg.Done()
			sid := fmt.Sprintf("s-%d", idx)
			usid := fmt.Sprintf("u-%d", idx)
			c := NewClient(sid, int64(idx%5), []string{"student"}, "cli", usid, "127.0.0.1:1000", nil)
			h.Register(c)
			h.JoinChannel(sid, 1)
			h.TouchHeartbeat(usid)
			h.BroadcastChannel(1, protocol.Frame{Opcode: protocol.OpPing}, sid)
			h.SendToUser(int64(idx%5), protocol.Frame{Opcode: protocol.OpPong})
			h.LeaveChannel(sid, 1)
			h.Unregister(sid)
		}(i)
	}
	wg.Wait()

	sessions, users := h.Stats()
	if sessions != 0 || users != 0 {
		t.Fatalf("expected clean hub after concurrent churn, got sessions=%d users=%d", sessions, users)
	}
}
