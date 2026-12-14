package server

import (
	"bufio"
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"context"
	"encoding/json"
	"net"
	"strings"
	"testing"
	"time"
)

func TestTCPAndUDPIntegration(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	cfg := config.Config{
		TCPAddr:            "127.0.0.1:0",
		UDPAddr:            "127.0.0.1:0",
		InternalAddr:       "127.0.0.1:0",
		InternalSyncSecret: "test-secret",
	}

	h := hub.New()
	tcpSrv, err := StartTCP(ctx, cfg, h)
	if err != nil {
		t.Fatalf("StartTCP failed: %v", err)
	}
	defer func() { _ = tcpSrv.Shutdown() }()

	udpSrv, err := StartUDP(ctx, cfg.UDPAddr, h)
	if err != nil {
		t.Fatalf("StartUDP failed: %v", err)
	}
	defer func() { _ = udpSrv.Close() }()

	// Connect TCP client
	conn, err := net.DialTimeout("tcp", tcpSrv.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatalf("tcp dial failed: %v", err)
	}
	defer func() { _ = conn.Close() }()

	// 1. PING -> PONG
	ping, _ := protocol.NewJSONFrame(protocol.OpPing, protocol.FlagNone, 1, map[string]string{})
	if err := protocol.WriteFrame(conn, ping); err != nil {
		t.Fatal(err)
	}
	pong, err := protocol.ReadFrame(conn)
	if err != nil {
		t.Fatal(err)
	}
	if pong.Opcode != protocol.OpPong || pong.RequestID != 1 {
		t.Fatalf("unexpected pong: %+v", pong)
	}

	// 2. AUTH_HELLO (dev token) -> AUTH_OK with sid
	authReq, _ := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, 2, AuthHelloRequest{
		Token:      "dev:41:student",
		ClientType: "cli",
	})
	if err := protocol.WriteFrame(conn, authReq); err != nil {
		t.Fatal(err)
	}
	authRespFrame, err := protocol.ReadFrame(conn)
	if err != nil {
		t.Fatal(err)
	}
	if authRespFrame.Opcode != protocol.OpAuthOK {
		t.Fatalf("expected OpAuthOK, got 0x%04X (%s)", authRespFrame.Opcode, string(authRespFrame.Payload))
	}
	authOK, err := protocol.DecodeJSON[AuthOKResponse](authRespFrame)
	if err != nil {
		t.Fatal(err)
	}
	if authOK.UserID != 41 || authOK.SID == "" {
		t.Fatalf("unexpected AuthOKResponse: %+v", authOK)
	}

	// 3. Unicast UDP_HEARTBEAT using sid -> UDP_ACK
	udpConn, err := net.DialTimeout("udp4", udpSrv.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatalf("udp dial failed: %v", err)
	}
	defer func() { _ = udpConn.Close() }()

	hbDG, _ := protocol.NewJSONDatagram(protocol.OpUDPHeartbeat, protocol.FlagNone, protocol.UDPHeartbeatPayload{
		SID: authOK.SID,
		TS:  time.Now().Unix(),
	})
	hbBytes, _ := protocol.EncodeDatagram(hbDG)
	if _, err := udpConn.Write(hbBytes); err != nil {
		t.Fatal(err)
	}

	_ = udpConn.SetReadDeadline(time.Now().Add(2 * time.Second))
	ackBuf := make([]byte, protocol.MaxUDPDatagram)
	n, err := udpConn.Read(ackBuf)
	if err != nil {
		t.Fatalf("udp ack read failed: %v", err)
	}
	ackDG, err := protocol.DecodeDatagram(ackBuf[:n])
	if err != nil || ackDG.Opcode != protocol.OpUDPAck {
		t.Fatalf("unexpected udp ack: err=%v dg=%+v", err, ackDG)
	}

	// 4. LOGOUT cleanly removes client from Hub
	logoutFrame, _ := protocol.NewJSONFrame(protocol.OpLogout, protocol.FlagNone, 3, map[string]bool{})
	if err := protocol.WriteFrame(conn, logoutFrame); err != nil {
		t.Fatal(err)
	}
	logoutAck, err := protocol.ReadFrame(conn)
	if err != nil || logoutAck.Opcode != protocol.OpAuthOK {
		t.Fatalf("expected logout ack, got err=%v frame=%+v", err, logoutAck)
	}

	// Wait briefly for server goroutine to unregister session
	deadline := time.Now().Add(time.Second)
	for time.Now().Before(deadline) {
		sessions, _ := h.Stats()
		if sessions == 0 {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if sessions, _ := h.Stats(); sessions != 0 {
		t.Fatalf("expected 0 active sessions after logout, got %d", sessions)
	}
}

func TestInternalSyncServerAuthAndDispatch(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	var receivedEvent string
	syncSrv, err := StartInternalSync(ctx, "127.0.0.1:0", "top-secret", func(event string, _ json.RawMessage) error {
		receivedEvent = event
		return nil
	})
	if err != nil {
		t.Fatalf("StartInternalSync failed: %v", err)
	}
	defer func() { _ = syncSrv.Close() }()

	conn, err := net.DialTimeout("tcp", syncSrv.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()

	reader := bufio.NewReader(conn)

	// Wrong secret rejected
	_, _ = conn.Write([]byte(`{"secret":"wrong","event":"attendance.corrected","payload":{}}` + "\n"))
	line, err := reader.ReadString('\n')
	if err != nil || !strings.Contains(line, `"unauthorized"`) {
		t.Fatalf("expected unauthorized response, got err=%v line=%q", err, line)
	}

	// Valid secret accepted
	_, _ = conn.Write([]byte(`{"secret":"top-secret","event":"attendance.corrected","payload":{"student_id":41}}` + "\n"))
	line, err = reader.ReadString('\n')
	if err != nil || !strings.Contains(line, `"ok":true`) {
		t.Fatalf("expected ok response, got err=%v line=%q", err, line)
	}
	if receivedEvent != "attendance.corrected" {
		t.Fatalf("expected event attendance.corrected, got %q", receivedEvent)
	}
}
