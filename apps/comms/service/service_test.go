package service

import (
	"bytes"
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"comms/storage"
	"comms/storage/sqlcgen"
	"comms/syncer"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

type testEnv struct {
	db      *storage.DB
	hub     *hub.Hub
	svc     *Service
	stuCli  *hub.Client
	waliCli *hub.Client
	admCli  *hub.Client
	homChID int64
	subChID int64
}

func setupTestEnv(t *testing.T) *testEnv {
	t.Helper()
	tmp := t.TempDir()
	db, err := storage.Open(filepath.Join(tmp, "comms.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })

	cfg := config.Config{
		UploadDir: filepath.Join(tmp, "uploads"),
	}
	h := hub.New()
	sy := syncer.New(cfg, db, h)

	stuID := int64(41)
	waliID := int64(5)
	mathID := int64(6)

	ctx := context.Background()
	if err := sy.ApplySnapshot(ctx, syncer.Snapshot{
		AcademicYears: []syncer.AcademicYearDTO{{ID: 1, YearLabel: "2026/2027", IsActive: true}},
		Users: []syncer.UserDTO{
			{UserID: 1, Name: "Admin TU", Roles: []string{"admin"}, IsActive: true},
			{UserID: 5, Name: "Bu Sari", Roles: []string{"teacher"}, TeacherID: &waliID, IsActive: true},
			{UserID: 6, Name: "Pak Budi", Roles: []string{"teacher"}, TeacherID: &mathID, IsActive: true},
			{UserID: 41, Name: "Siti Aminah", Roles: []string{"student"}, StudentID: &stuID, IsActive: true},
		},
		StudyGroups: []syncer.StudyGroupDTO{
			{ID: 7, AcademicYearID: 1, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &waliID},
		},
		Enrollments: []syncer.EnrollmentDTO{
			{ID: 1, StudentID: stuID, StudyGroupID: 7, AcademicYearID: 1, Status: "active"},
		},
		Schedules: []syncer.ScheduleDTO{
			{ID: 12, StudyGroupID: 7, SubjectID: 3, SubjectName: "Matematika", TeacherID: mathID, DayOfWeek: 1, StartTime: "07:00", EndTime: "07:40"},
		},
	}); err != nil {
		t.Fatal(err)
	}

	svc := New(cfg, db, h)
	svc.nowFn = func() time.Time {
		return time.Date(2026, 12, 14, 8, 0, 0, 0, wibLocation())
	}

	stuCli := hub.NewClient("s-stu", 41, []string{"student"}, "android", "u1", "127.0.0.1:1", nil)
	waliCli := hub.NewClient("s-wali", 5, []string{"teacher", "homeroom"}, "desktop", "u2", "127.0.0.1:2", nil)
	admCli := hub.NewClient("s-adm", 1, []string{"admin"}, "desktop", "u3", "127.0.0.1:3", nil)
	h.Register(stuCli)
	h.Register(waliCli)
	h.Register(admCli)
	svc.SubscribeUserChannels(ctx, stuCli.SessionID, 41)
	svc.SubscribeUserChannels(ctx, waliCli.SessionID, 5)
	svc.SubscribeUserChannels(ctx, admCli.SessionID, 1)

	chs, err := db.ReadQ.ListChannelsByYear(ctx, 1)
	if err != nil {
		t.Fatal(err)
	}
	var homID, subID int64
	for _, ch := range chs {
		if ch.Kind == "homeroom" {
			homID = ch.ID
		} else if ch.Kind == "subject" {
			subID = ch.ID
		}
	}

	return &testEnv{
		db: db, hub: h, svc: svc,
		stuCli: stuCli, waliCli: waliCli, admCli: admCli,
		homChID: homID, subChID: subID,
	}
}

func makeFrame(t *testing.T, op uint16, reqID uint32, body any) protocol.Frame {
	t.Helper()
	f, err := protocol.NewJSONFrame(op, protocol.FlagNone, reqID, body)
	if err != nil {
		t.Fatal(err)
	}
	return f
}

func assertServiceErrCode(t *testing.T, err error, want string) {
	t.Helper()
	if err == nil {
		t.Fatalf("expected error %q, got nil", want)
	}
	se, ok := err.(*ServiceError)
	if !ok || se.Code != want {
		t.Fatalf("expected ServiceError(%q), got %v", want, err)
	}
}

func uploadTestPNG(t *testing.T, env *testEnv, c *hub.Client, scopeKind string, scopeID int64, size int) string {
	t.Helper()
	ctx := context.Background()
	raw := make([]byte, size)
	copy(raw, []byte{0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A})
	for i := 8; i < len(raw); i++ {
		raw[i] = byte(i % 251)
	}
	sum := sha256.Sum256(raw)
	sumHex := hex.EncodeToString(sum[:])

	initResp, _, err := env.svc.Dispatch(ctx, c, makeFrame(t, protocol.OpFileUploadInit, 1, map[string]any{
		"scope_kind": scopeKind,
		"scope_id":   scopeID,
		"filename":   "bukti.png",
		"mime_type":  "image/png",
		"byte_size":  len(raw),
		"sha256":     sumHex,
	}), nil)
	if err != nil {
		t.Fatalf("initUpload failed: %v", err)
	}
	initData, _ := protocol.DecodeJSON[struct {
		UploadID  string `json:"upload_id"`
		ChunkSize int    `json:"chunk_size"`
	}](initResp)

	uidBytes, _ := hex.DecodeString(initData.UploadID)
	var uid [16]byte
	copy(uid[:], uidBytes)

	var idx uint32
	for off := 0; off < len(raw); off += protocol.MaxChunkData {
		end := off + protocol.MaxChunkData
		if end > len(raw) {
			end = len(raw)
		}
		payload, _ := protocol.EncodeChunk(protocol.ChunkPayload{
			UploadID:   uid,
			ChunkIndex: idx,
			Data:       raw[off:end],
		})
		_, _, err := env.svc.Dispatch(ctx, c, protocol.Frame{
			Version:   protocol.ProtocolVersion,
			Opcode:    protocol.OpFileUploadChunk,
			Flags:     protocol.FlagBinary,
			RequestID: 10 + idx,
			Payload:   payload,
		}, nil)
		if err != nil {
			t.Fatalf("chunk %d failed: %v", idx, err)
		}
		idx++
	}

	doneResp, _, err := env.svc.Dispatch(ctx, c, makeFrame(t, protocol.OpFileUploadDone, 99, map[string]string{
		"upload_id": initData.UploadID,
	}), nil)
	if err != nil {
		t.Fatalf("finalizeUpload failed: %v", err)
	}
	var out struct {
		Attachment sqlcgen.Attachment `json:"attachment"`
	}
	if err := json.Unmarshal(doneResp.Payload, &out); err != nil {
		t.Fatal(err)
	}
	return out.Attachment.ID
}

func TestPillar2ChannelsPinAckMuteAndModeration(t *testing.T) {
	env := setupTestEnv(t)
	ctx := context.Background()

	// Teacher sends pinned Today Banner in Subject channel
	resp, _, err := env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpChannelMsgSend, 1, map[string]any{
		"channel_id":      env.subChID,
		"body":            "Jam ke-2 pindah ke Lab Komputer",
		"is_pinned":       true,
		"is_today_banner": true,
	}), nil)
	if err != nil {
		t.Fatalf("teacher send failed: %v", err)
	}
	var sent struct {
		Message sqlcgen.ChannelMessage `json:"message"`
	}
	_ = json.Unmarshal(resp.Payload, &sent)

	// Student receives broadcast + Tier-1 notification
	select {
	case ev := <-env.stuCli.Send:
		if ev.Opcode != protocol.OpChannelMsgEvent {
			t.Fatalf("expected OpChannelMsgEvent, got 0x%04X", ev.Opcode)
		}
	case <-time.After(time.Second):
		t.Fatal("timed out waiting for channel broadcast")
	}

	// Student taps "Mengerti" (ack)
	ackResp, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpChannelAckSend, 2, map[string]any{
		"channel_id": env.subChID,
		"message_id": sent.Message.ID,
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(ackResp.Payload), `"ack_count":1`) {
		t.Fatalf("expected ack_count 1, got %s", string(ackResp.Payload))
	}

	// ListChannels includes today_banners
	listResp, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpChannelListReq, 3, map[string]any{}), nil)
	if err != nil || !strings.Contains(string(listResp.Payload), "Lab Komputer") {
		t.Fatalf("expected today_banners in listChannels: err=%v body=%s", err, string(listResp.Payload))
	}

	// Students cannot attach files in class channels
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpFileUploadInit, 4, map[string]any{
		"scope_kind": "channel",
		"scope_id":   env.homChID,
		"filename":   "meme.png",
		"mime_type":  "image/png",
		"byte_size":  100,
		"sha256":     strings.Repeat("a", 64),
	}), nil)
	assertServiceErrCode(t, err, "student_attachment_forbidden")

	// Mute student in channel, verify blocked from posting in channel, STILL allowed to open lesson inquiry!
	_, _, err = env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpChannelModAction, 5, map[string]any{
		"channel_id":      env.homChID,
		"action":          "mute_student",
		"student_user_id": 41,
		"duration_hours":  24,
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpChannelMsgSend, 6, map[string]any{
		"channel_id": env.homChID,
		"body":       "spam",
	}), nil)
	assertServiceErrCode(t, err, "student_muted")

	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpInquiryOpenReq, 7, map[string]any{
		"schedule_id":     12,
		"lesson_date":     "2026-12-14",
		"reason_category": "gps_error",
		"note":            "GPS di Lab tidak terbaca",
	}), nil)
	if err != nil {
		t.Fatalf("muted student must still be allowed to open lesson inquiry: %v", err)
	}
}

func TestPillar1LessonInquiry7DayCutoffAndStudentImage(t *testing.T) {
	env := setupTestEnv(t)
	ctx := context.Background()

	// 8 days ago -> rejected
	_, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpInquiryOpenReq, 1, map[string]any{
		"schedule_id":     12,
		"lesson_date":     "2026-12-06",
		"reason_category": "gps_error",
	}), nil)
	assertServiceErrCode(t, err, "inquiry_window_expired")

	// Future date -> rejected
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpInquiryOpenReq, 2, map[string]any{
		"schedule_id":     12,
		"lesson_date":     "2026-12-15",
		"reason_category": "gps_error",
	}), nil)
	assertServiceErrCode(t, err, "future_date")

	// Teacher cannot upload image in lesson inquiry
	_, _, err = env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpFileUploadInit, 3, map[string]any{
		"scope_kind": "lesson_inquiry",
		"scope_id":   0,
		"filename":   "x.png",
		"mime_type":  "image/png",
		"byte_size":  100,
		"sha256":     strings.Repeat("b", 64),
	}), nil)
	assertServiceErrCode(t, err, "teacher_attachment_forbidden")

	// Student uploads 70 KiB PNG (3 chunks) and opens inquiry 6 days ago
	attID := uploadTestPNG(t, env, env.stuCli, "lesson_inquiry", 0, 70*1024)
	openResp, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpInquiryOpenReq, 4, map[string]any{
		"schedule_id":     12,
		"lesson_date":     "2026-12-08",
		"reason_category": "gps_error",
		"note":            "Lokasi ruang gagal terbaca",
		"attachment_id":   attID,
	}), nil)
	if err != nil {
		t.Fatalf("openLessonInquiry failed: %v", err)
	}
	var opened struct {
		Thread sqlcgen.Thread `json:"thread"`
	}
	_ = json.Unmarshal(openResp.Payload, &opened)

	// Duplicate for same slot -> rejected
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpInquiryOpenReq, 5, map[string]any{
		"schedule_id":     12,
		"lesson_date":     "2026-12-08",
		"reason_category": "device_issue",
	}), nil)
	assertServiceErrCode(t, err, "inquiry_already_exists")

	// Teacher closes without change -> locks thread
	_, _, err = env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpThreadCloseNoChange, 6, map[string]any{
		"thread_id": opened.Thread.ID,
		"reason":    "Siswa tercatat tidak berada di kelas",
	}), nil)
	if err != nil {
		t.Fatalf("closeInquiryNoChange failed: %v", err)
	}

	// Replying after close -> thread_locked
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpThreadMsgSend, 7, map[string]any{
		"thread_id": opened.Thread.ID,
		"body":      "Tapi Bu saya di kantin",
	}), nil)
	assertServiceErrCode(t, err, "thread_locked")
}

func TestFileDownloadAndQuarantine(t *testing.T) {
	env := setupTestEnv(t)
	ctx := context.Background()

	attID := uploadTestPNG(t, env, env.stuCli, "lesson_inquiry", 0, 70*1024)

	var streamedChunks int
	var assembled bytes.Buffer
	doneResp, _, err := env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpFileDownloadReq, 1, map[string]string{
		"attachment_id": attID,
	}), func(extra protocol.Frame) error {
		if extra.Opcode == protocol.OpFileDownloadChunk {
			ch, decErr := protocol.DecodeChunk(extra.Payload)
			if decErr != nil {
				return decErr
			}
			assembled.Write(ch.Data)
			streamedChunks++
		}
		return nil
	})
	if err != nil {
		t.Fatalf("downloadFile failed: %v", err)
	}
	if streamedChunks != 3 || assembled.Len() != 70*1024 {
		t.Fatalf("expected 3 chunks / 71680 bytes, got chunks=%d len=%d (%s)", streamedChunks, assembled.Len(), string(doneResp.Payload))
	}

	// Quarantine attachment -> student blocked, admin allowed
	if err := env.db.WriteQ.SetAttachmentQuarantined(ctx, sqlcgen.SetAttachmentQuarantinedParams{
		IsQuarantined: 1,
		ID:            attID,
	}); err != nil {
		t.Fatal(err)
	}
	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpFileDownloadReq, 2, map[string]string{
		"attachment_id": attID,
	}), nil)
	assertServiceErrCode(t, err, "attachment_quarantined")

	_, _, err = env.svc.Dispatch(ctx, env.admCli, makeFrame(t, protocol.OpFileDownloadReq, 3, map[string]string{
		"attachment_id": attID,
	}), func(protocol.Frame) error { return nil })
	if err != nil {
		t.Fatalf("admin should still download quarantined attachment for review: %v", err)
	}
}

func TestSafetyReportsRoutingAndCrossDeviceReadSync(t *testing.T) {
	env := setupTestEnv(t)
	ctx := context.Background()

	// Student posts a message, Teacher posts a message
	stuMsgResp, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpChannelMsgSend, 1, map[string]any{
		"channel_id": env.homChID,
		"body":       "kata kasar",
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	var stuMsg struct {
		Message sqlcgen.ChannelMessage `json:"message"`
	}
	_ = json.Unmarshal(stuMsgResp.Payload, &stuMsg)

	teachMsgResp, _, err := env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpChannelMsgSend, 2, map[string]any{
		"channel_id": env.homChID,
		"body":       "pesan guru",
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	var teachMsg struct {
		Message sqlcgen.ChannelMessage `json:"message"`
	}
	_ = json.Unmarshal(teachMsgResp.Payload, &teachMsg)

	// Student reports teacher -> MUST route to admin_only, invisible to teachers!
	repAdultResp, _, err := env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpReportCreate, 3, map[string]any{
		"target_kind":       "channel_message",
		"target_message_id": teachMsg.Message.ID,
		"category":          "inappropriate_content",
		"note":              "Mohon ditinjau Admin",
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(repAdultResp.Payload), `"route_scope":"admin_only"`) {
		t.Fatalf("expected admin_only route_scope, got %s", string(repAdultResp.Payload))
	}

	// Teacher lists reports -> must NOT see admin_only report against teacher
	teachList, _, err := env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpReportListReq, 4, map[string]any{}), nil)
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(teachList.Payload), "pesan guru") {
		t.Fatalf("teacher must NOT see adult report against teacher: %s", string(teachList.Payload))
	}

	// Admin sees it and resolves it
	admList, _, err := env.svc.Dispatch(ctx, env.admCli, makeFrame(t, protocol.OpReportListReq, 5, map[string]any{}), nil)
	if err != nil || !strings.Contains(string(admList.Payload), "pesan guru") {
		t.Fatalf("admin should see adult report: err=%v body=%s", err, string(admList.Payload))
	}

	// Wali reports student message -> routes to homeroom_staff, resolved with hide_message
	repStuResp, _, err := env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpReportCreate, 6, map[string]any{
		"target_kind":       "channel_message",
		"target_message_id": stuMsg.Message.ID,
		"category":          "bullying_harassment",
	}), nil)
	if err != nil {
		t.Fatal(err)
	}
	var createdRep struct {
		Report sqlcgen.SafetyReport `json:"report"`
	}
	_ = json.Unmarshal(repStuResp.Payload, &createdRep)

	_, _, err = env.svc.Dispatch(ctx, env.waliCli, makeFrame(t, protocol.OpReportResolve, 7, map[string]any{
		"report_id":       createdRep.Report.ID,
		"outcome":         "action_taken",
		"resolution_note": "Pesan disembunyikan",
		"hide_message":    true,
	}), nil)
	if err != nil {
		t.Fatal(err)
	}

	// Cross-device Read-Sync: second session of student receives OpReadSyncSet
	stuDesktop := hub.NewClient("s-stu-desk", 41, []string{"student"}, "desktop", "u4", "127.0.0.1:4", nil)
	env.hub.Register(stuDesktop)

	_, _, err = env.svc.Dispatch(ctx, env.stuCli, makeFrame(t, protocol.OpReadSyncSet, 8, map[string]any{
		"mark_all_notifs": true,
		"scope_type":      "channel",
		"scope_id":        env.homChID,
		"last_read_id":    stuMsg.Message.ID,
	}), nil)
	if err != nil {
		t.Fatal(err)
	}

	select {
	case ev := <-stuDesktop.Send:
		if ev.Opcode != protocol.OpReadSyncSet {
			t.Fatalf("expected OpReadSyncSet on desktop device, got 0x%04X", ev.Opcode)
		}
	case <-time.After(time.Second):
		t.Fatal("timed out waiting for cross-device read-sync")
	}
}
