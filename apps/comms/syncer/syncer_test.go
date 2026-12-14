package syncer

import (
	"comms/config"
	"comms/hub"
	"comms/protocol"
	"comms/storage"
	"comms/storage/sqlcgen"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"testing"
	"time"
)

func TestPullSnapshotAndReconcileChannels(t *testing.T) {
	db, err := storage.Open(filepath.Join(t.TempDir(), "sync.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()

	stuID := int64(41)
	teachID := int64(5)

	snap := Snapshot{
		AcademicYears: []AcademicYearDTO{
			{ID: 1, YearLabel: "2025/2026", IsActive: false},
			{ID: 2, YearLabel: "2026/2027", IsActive: true},
		},
		Users: []UserDTO{
			{UserID: 41, Name: "Siti", Roles: []string{"student"}, StudentID: &stuID, IsActive: true},
			{UserID: 5, Name: "Bu Sari", Roles: []string{"teacher"}, TeacherID: &teachID, IsActive: true},
		},
		StudyGroups: []StudyGroupDTO{
			{ID: 7, AcademicYearID: 2, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &teachID, IsDeleted: false},
		},
		Enrollments: []EnrollmentDTO{
			{ID: 1, StudentID: stuID, StudyGroupID: 7, AcademicYearID: 2, Status: "active"},
		},
		Schedules: []ScheduleDTO{
			{ID: 12, StudyGroupID: 7, SubjectID: 3, SubjectName: "Matematika", TeacherID: teachID, DayOfWeek: 1, StartTime: "07:00", EndTime: "07:40"},
		},
		OpenRequests: []OpenRequestDTO{
			{RequestID: 22, StudentUserID: 41, StudyGroupID: 7, AcademicYearID: 2, Kind: "sick", StartDate: "2026-12-13", EndDate: "2026-12-13", Reason: "Demam"},
		},
	}

	ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get("X-Internal-Secret") != "sync-secret" {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		_ = json.NewEncoder(w).Encode(snap)
	}))
	defer ts.Close()

	s := New(config.Config{
		RubyInternalURL:    ts.URL,
		InternalSyncSecret: "sync-secret",
	}, db, hub.New())

	ctx := context.Background()
	if err := s.PullSnapshot(ctx); err != nil {
		t.Fatalf("PullSnapshot failed: %v", err)
	}

	channels, err := db.ReadQ.ListChannelsByYear(ctx, 2)
	if err != nil {
		t.Fatal(err)
	}
	if len(channels) != 3 {
		t.Fatalf("expected 3 channels (school, homeroom, subject), got %d: %+v", len(channels), channels)
	}

	reqID := int64(22)
	th, err := db.ReadQ.GetThreadByLeaveRequestID(ctx, &reqID)
	if err != nil || th.Status != "open" {
		t.Fatalf("expected open leave_request thread, got err=%v th=%+v", err, th)
	}

	// Mark schedule deleted and re-apply: subject channel must be archived automatically
	snap.Schedules[0].IsDeleted = true
	if err := s.ApplySnapshot(ctx, snap); err != nil {
		t.Fatal(err)
	}
	channelsAfter, err := db.ReadQ.ListChannelsByYear(ctx, 2)
	if err != nil {
		t.Fatal(err)
	}
	archivedCount := 0
	for _, ch := range channelsAfter {
		if ch.Kind == "subject" && ch.IsArchived == 1 {
			archivedCount++
		}
	}
	if archivedCount != 1 {
		t.Fatalf("expected deleted schedule's subject channel to be archived, got %+v", channelsAfter)
	}
}

func TestHandleEventsAutoLockAndDisconnect(t *testing.T) {
	db, err := storage.Open(filepath.Join(t.TempDir(), "events.db"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()

	h := hub.New()
	cStu := hub.NewClient("sess-stu", 41, []string{"student"}, "android", "sid-stu", "192.168.1.12:1", nil)
	cTeach := hub.NewClient("sess-teach", 5, []string{"teacher"}, "desktop", "sid-teach", "192.168.1.11:1", nil)
	h.Register(cStu)
	h.Register(cTeach)

	s := New(config.Config{}, db, h)
	ctx := context.Background()
	now := time.Now().UTC().Format(time.RFC3339)
	stuID := int64(41)
	teachID := int64(5)

	if err := s.ApplySnapshot(ctx, Snapshot{
		AcademicYears: []AcademicYearDTO{{ID: 1, YearLabel: "2026/2027", IsActive: true}},
		Users: []UserDTO{
			{UserID: 41, Name: "Siti", Roles: []string{"student"}, StudentID: &stuID, IsActive: true},
			{UserID: 5, Name: "Bu Sari", Roles: []string{"teacher"}, TeacherID: &teachID, IsActive: true},
		},
		StudyGroups: []StudyGroupDTO{{ID: 7, AcademicYearID: 1, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &teachID}},
		Enrollments: []EnrollmentDTO{{ID: 1, StudentID: stuID, StudyGroupID: 7, AcademicYearID: 1, Status: "active"}},
		Schedules:   []ScheduleDTO{{ID: 12, StudyGroupID: 7, SubjectID: 3, SubjectName: "Matematika", TeacherID: teachID, DayOfWeek: 1, StartTime: "07:00", EndTime: "07:40"}},
	}); err != nil {
		t.Fatal(err)
	}

	// 1. request.created creates thread + pushes Tier-1 notif to teacher
	if err := s.HandleEvent(ctx, "request.created", json.RawMessage(`{
		"request_id": 55, "student_user_id": 41, "study_group_id": 7, "academic_year_id": 1,
		"kind": "sick", "start_date": "2026-12-14", "end_date": "2026-12-14", "reason": "Demam"
	}`)); err != nil {
		t.Fatal(err)
	}

	select {
	case f := <-cTeach.Send:
		if f.Opcode != protocol.OpNotifPush {
			t.Fatalf("expected OpNotifPush to teacher, got 0x%04X", f.Opcode)
		}
	case <-time.After(time.Second):
		t.Fatal("timed out waiting for teacher notification")
	}

	// 2. request.closed locks thread + pushes state & notif to student
	if err := s.HandleEvent(ctx, "request.closed", json.RawMessage(`{
		"request_id": 55, "outcome": "accepted", "closed_by_user_id": 5, "closed_by_name": "Bu Sari", "written": 3, "kept": 0
	}`)); err != nil {
		t.Fatal(err)
	}

	reqID := int64(55)
	th, err := db.ReadQ.GetThreadByLeaveRequestID(ctx, &reqID)
	if err != nil || th.Status != "accepted" || th.LockedAt == nil {
		t.Fatalf("expected locked accepted thread, got err=%v th=%+v", err, th)
	}

	// 3. attendance.corrected auto-locks open lesson inquiry
	schedID := int64(12)
	lessonDate := "2026-12-14"
	cat := "gps_error"
	inq, err := db.WriteQ.CreateLessonInquiryThread(ctx, sqlcgen.CreateLessonInquiryThreadParams{
		AcademicYearID: 1, StudentUserID: 41, StudyGroupID: 7,
		RefScheduleID: &schedID, LessonDate: &lessonDate, ReasonCategory: &cat, CreatedAt: now,
	})
	if err != nil {
		t.Fatal(err)
	}

	if err := s.HandleEvent(ctx, "attendance.corrected", json.RawMessage(`{
		"student_user_id": 41, "schedule_id": 12, "date": "2026-12-14",
		"from_status": "absent", "to_status": "present", "reason": "GPS Lab error",
		"corrected_by_user_id": 5, "corrected_by_name": "Bu Sari"
	}`)); err != nil {
		t.Fatal(err)
	}

	inqAfter, err := db.ReadQ.GetThreadByID(ctx, inq.ID)
	if err != nil || inqAfter.Status != "resolved_changed" || inqAfter.LockedAt == nil {
		t.Fatalf("expected inquiry resolved_changed & locked, got err=%v inq=%+v", err, inqAfter)
	}

	// 4. device.reset disconnects student session from Hub
	if err := s.HandleEvent(ctx, "device.reset", json.RawMessage(`{"user_id": 41}`)); err != nil {
		t.Fatal(err)
	}
	sessions, _ := h.Stats()
	if sessions != 1 {
		t.Fatalf("expected 1 remaining session (teacher), got %d", sessions)
	}
}
