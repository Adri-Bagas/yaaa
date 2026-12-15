package server

import (
	"bufio"
	"comms/auth"
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"comms/service"
	"comms/storage"
	"comms/storage/sqlcgen"
	"comms/syncer"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"net"
	"path/filepath"
	"slices"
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

func TestTCPAuthWithRealHS256JWTAndSQLiteScope(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	db, err := storage.Open(filepath.Join(t.TempDir(), "tcp_auth.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()

	now := time.Now().UTC().Format(time.RFC3339)
	teachID := int64(5)
	if err := db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpsertAcademicYear(ctx, sqlcgen.UpsertAcademicYearParams{
			ID: 1, YearLabel: "2026/2027", IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 5, Name: "Bu Sari", RolesJson: `["teacher"]`, TeacherID: &teachID, IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 99, Name: "Nonaktif", RolesJson: `["student"]`, IsActive: 0, SyncedAt: now,
		}); err != nil {
			return err
		}
		return q.UpsertStudyGroup(ctx, sqlcgen.UpsertStudyGroupParams{
			ID: 7, AcademicYearID: 1, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &teachID, IsDeleted: 0, SyncedAt: now,
		})
	}); err != nil {
		t.Fatal(err)
	}

	secret := "ruby-shared-jwt-secret"
	cfg := config.Config{
		TCPAddr:   "127.0.0.1:0",
		JWTSecret: secret,
	}
	h := hub.New()
	tcpSrv, err := StartTCP(ctx, cfg, h, TCPServerOptions{DB: db})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tcpSrv.Shutdown() }()

	conn, err := net.DialTimeout("tcp", tcpSrv.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = conn.Close() }()

	// 1. Inactive user JWT is rejected with OpAuthErr
	inactiveTok := auth.SignHS256(auth.Claims{Sub: 99, Dev: 1, Exp: time.Now().Add(time.Hour).Unix()}, secret)
	badAuth, _ := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, 1, AuthHelloRequest{
		Token: inactiveTok, ClientType: "desktop",
	})
	_ = protocol.WriteFrame(conn, badAuth)
	badResp, err := protocol.ReadFrame(conn)
	if err != nil || badResp.Opcode != protocol.OpAuthErr {
		t.Fatalf("expected OpAuthErr for inactive user, got err=%v frame=%+v", err, badResp)
	}

	// 2. Active teacher/wali JWT gets derived homeroom role from SQLite
	tok := auth.SignHS256(auth.Claims{Sub: 5, Dev: 2, Exp: time.Now().Add(time.Hour).Unix()}, secret)
	authReq, _ := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, 2, AuthHelloRequest{
		Token: tok, ClientType: "desktop",
	})
	_ = protocol.WriteFrame(conn, authReq)
	resp, err := protocol.ReadFrame(conn)
	if err != nil || resp.Opcode != protocol.OpAuthOK {
		t.Fatalf("expected OpAuthOK, got err=%v frame=%+v", err, resp)
	}
	okBody, err := protocol.DecodeJSON[AuthOKResponse](resp)
	if err != nil {
		t.Fatal(err)
	}
	if okBody.UserID != 5 || okBody.Name != "Bu Sari" || !slices.Contains(okBody.Roles, "homeroom") {
		t.Fatalf("unexpected AuthOKResponse: %+v", okBody)
	}
}

func TestPhase3LiveTCPEndToEnd(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	tmp := t.TempDir()
	db, err := storage.Open(filepath.Join(tmp, "e2e.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()

	cfg := config.Config{
		TCPAddr:   "127.0.0.1:0",
		UploadDir: filepath.Join(tmp, "uploads"),
	}
	h := hub.New()
	sy := syncer.New(cfg, db, h)
	stuID := int64(41)
	teachID := int64(5)
	if err := sy.ApplySnapshot(ctx, syncer.Snapshot{
		AcademicYears: []syncer.AcademicYearDTO{{ID: 1, YearLabel: "2026/2027", IsActive: true}},
		Users: []syncer.UserDTO{
			{UserID: 5, Name: "Bu Sari", Roles: []string{"teacher"}, TeacherID: &teachID, IsActive: true},
			{UserID: 41, Name: "Siti", Roles: []string{"student"}, StudentID: &stuID, IsActive: true},
		},
		StudyGroups: []syncer.StudyGroupDTO{{ID: 7, AcademicYearID: 1, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &teachID}},
		Enrollments: []syncer.EnrollmentDTO{{ID: 1, StudentID: stuID, StudyGroupID: 7, AcademicYearID: 1, Status: "active"}},
	}); err != nil {
		t.Fatal(err)
	}

	svc := service.New(cfg, db, h)
	tcpSrv, err := StartTCP(ctx, cfg, h, TCPServerOptions{
		DB: db,
		OnAuthenticated: func(cctx context.Context, c *hub.Client) {
			svc.SubscribeUserChannels(cctx, c.SessionID, c.UserID)
		},
		OnDisconnected: svc.CleanupSession,
		Dispatch:       svc.Dispatch,
	})
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tcpSrv.Shutdown() }()

	dialAndAuth := func(tok string) net.Conn {
		c, err := net.DialTimeout("tcp", tcpSrv.Addr().String(), 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		f, _ := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, 1, AuthHelloRequest{
			Token: tok, ClientType: "cli",
		})
		_ = protocol.WriteFrame(c, f)
		r, err := protocol.ReadFrame(c)
		if err != nil || r.Opcode != protocol.OpAuthOK {
			t.Fatalf("auth failed: err=%v r=%+v", err, r)
		}
		return c
	}

	cTeach := dialAndAuth("dev:5:teacher")
	defer func() { _ = cTeach.Close() }()
	cStu := dialAndAuth("dev:41:student")
	defer func() { _ = cStu.Close() }()

	// Wait briefly for OnAuthenticated channel subscription
	time.Sleep(30 * time.Millisecond)

	// Student lists channels
	listReq, _ := protocol.NewJSONFrame(protocol.OpChannelListReq, protocol.FlagNone, 2, map[string]any{})
	_ = protocol.WriteFrame(cStu, listReq)
	listResp, err := protocol.ReadFrame(cStu)
	if err != nil || listResp.Opcode != protocol.OpChannelListRes {
		t.Fatalf("expected OpChannelListRes, got err=%v f=%+v", err, listResp)
	}
	var chList struct {
		Channels []sqlcgen.Channel `json:"channels"`
	}
	_ = json.Unmarshal(listResp.Payload, &chList)
	var homID int64
	for _, ch := range chList.Channels {
		if ch.Kind == "homeroom" {
			homID = ch.ID
		}
	}
	if homID == 0 {
		t.Fatal("homeroom channel missing")
	}

	// Teacher sends channel message -> Student receives OpChannelMsgEvent over live TCP socket
	sendReq, _ := protocol.NewJSONFrame(protocol.OpChannelMsgSend, protocol.FlagNone, 3, map[string]any{
		"channel_id": homID,
		"body":       "Selamat pagi 7A!",
	})
	_ = protocol.WriteFrame(cTeach, sendReq)
	_, _ = protocol.ReadFrame(cTeach) // teacher's own response/event

	_ = cStu.SetReadDeadline(time.Now().Add(2 * time.Second))
	stuEv, err := protocol.ReadFrame(cStu)
	if err != nil || stuEv.Opcode != protocol.OpChannelMsgEvent {
		t.Fatalf("expected live OpChannelMsgEvent on student socket, got err=%v f=%+v", err, stuEv)
	}

	// Student performs live 2-chunk PNG upload over TCP
	pngBytes := make([]byte, 40*1024)
	copy(pngBytes, []byte{0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A})
	sum := sha256.Sum256(pngBytes)
	initF, _ := protocol.NewJSONFrame(protocol.OpFileUploadInit, protocol.FlagNone, 4, map[string]any{
		"scope_kind": "lesson_inquiry",
		"scope_id":   0,
		"filename":   "gps.png",
		"mime_type":  "image/png",
		"byte_size":  len(pngBytes),
		"sha256":     hex.EncodeToString(sum[:]),
	})
	_ = protocol.WriteFrame(cStu, initF)
	initResp, err := protocol.ReadFrame(cStu)
	if err != nil || initResp.Opcode != protocol.OpFileUploadInit {
		t.Fatalf("expected OpFileUploadInit resp, got err=%v f=%+v", err, initResp)
	}
	var initOut struct {
		UploadID string `json:"upload_id"`
	}
	_ = json.Unmarshal(initResp.Payload, &initOut)
	uidB, _ := hex.DecodeString(initOut.UploadID)
	var uid [16]byte
	copy(uid[:], uidB)

	for idx, off := range []int{0, protocol.MaxChunkData} {
		end := off + protocol.MaxChunkData
		if end > len(pngBytes) {
			end = len(pngBytes)
		}
		p, _ := protocol.EncodeChunk(protocol.ChunkPayload{UploadID: uid, ChunkIndex: uint32(idx), Data: pngBytes[off:end]})
		_ = protocol.WriteFrame(cStu, protocol.Frame{
			Version: protocol.ProtocolVersion, Opcode: protocol.OpFileUploadChunk, Flags: protocol.FlagBinary, RequestID: uint32(10 + idx), Payload: p,
		})
		ack, err := protocol.ReadFrame(cStu)
		if err != nil || ack.Opcode != protocol.OpFileUploadChunk {
			t.Fatalf("expected chunk ack, got err=%v f=%+v", err, ack)
		}
	}

	doneF, _ := protocol.NewJSONFrame(protocol.OpFileUploadDone, protocol.FlagNone, 20, map[string]string{"upload_id": initOut.UploadID})
	_ = protocol.WriteFrame(cStu, doneF)
	doneResp, err := protocol.ReadFrame(cStu)
	if err != nil || doneResp.Opcode != protocol.OpFileUploadDone {
		t.Fatalf("expected OpFileUploadDone, got err=%v f=%+v", err, doneResp)
	}
}

func TestUDPTypingBroadcastsScopeAndName(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	cfg := config.Config{TCPAddr: "127.0.0.1:0", UDPAddr: "127.0.0.1:0"}
	h := hub.New()
	tcpSrv, err := StartTCP(ctx, cfg, h)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tcpSrv.Shutdown() }()

	udpSrv, err := StartUDP(ctx, cfg.UDPAddr, h)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = udpSrv.Close() }()

	authClient := func(token string) (net.Conn, AuthOKResponse) {
		conn, err := net.DialTimeout("tcp", tcpSrv.Addr().String(), 2*time.Second)
		if err != nil {
			t.Fatal(err)
		}
		req, _ := protocol.NewJSONFrame(protocol.OpAuthHello, protocol.FlagNone, 1, AuthHelloRequest{
			Token: token, ClientType: "desktop",
		})
		_ = protocol.WriteFrame(conn, req)
		resp, err := protocol.ReadFrame(conn)
		if err != nil || resp.Opcode != protocol.OpAuthOK {
			t.Fatalf("auth failed: err=%v resp=%+v", err, resp)
		}
		ok, _ := protocol.DecodeJSON[AuthOKResponse](resp)
		return conn, ok
	}

	c1, ok1 := authClient("dev:10:teacher")
	defer func() { _ = c1.Close() }()
	c2, ok2 := authClient("dev:41:student")
	defer func() { _ = c2.Close() }()

	h.JoinChannel(ok1.SessionID, 7)
	h.JoinChannel(ok2.SessionID, 7)

	udpConn, err := net.DialTimeout("udp4", udpSrv.Addr().String(), 2*time.Second)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = udpConn.Close() }()

	dg, _ := protocol.NewJSONDatagram(protocol.OpUDPTyping, protocol.FlagNone, protocol.UDPTypingPayload{
		SID:     ok1.SID,
		Scope:   "channel",
		ScopeID: 7,
		Typing:  true,
		TS:      time.Now().Unix(),
	})
	raw, _ := protocol.EncodeDatagram(dg)
	_, _ = udpConn.Write(raw)

	_ = c2.SetReadDeadline(time.Now().Add(2 * time.Second))
	ev, err := protocol.ReadFrame(c2)
	if err != nil || ev.Opcode != protocol.OpUDPTyping {
		t.Fatalf("expected OpUDPTyping event, got err=%v frame=%+v", err, ev)
	}
	body, _ := protocol.DecodeJSON[map[string]any](ev)
	if body["scope"] != "channel" || int(body["scope_id"].(float64)) != 7 || body["typing"] != true || body["name"] == "" {
		t.Fatalf("unexpected typing payload: %+v", body)
	}

	// Outsider (not joined to channel 7) cannot spoof typing indicator into channel 7.
	cOut, okOut := authClient("dev:99:student")
	defer func() { _ = cOut.Close() }()
	dgOut, _ := protocol.NewJSONDatagram(protocol.OpUDPTyping, protocol.FlagNone, protocol.UDPTypingPayload{
		SID:     okOut.SID,
		Scope:   "channel",
		ScopeID: 7,
		Typing:  true,
		TS:      time.Now().Unix(),
	})
	rawOut, _ := protocol.EncodeDatagram(dgOut)
	_, _ = udpConn.Write(rawOut)

	_ = c2.SetReadDeadline(time.Now().Add(120 * time.Millisecond))
	if spoof, err := protocol.ReadFrame(c2); err == nil {
		t.Fatalf("expected non-member UDP typing to be dropped, got frame=%+v", spoof)
	}
}
