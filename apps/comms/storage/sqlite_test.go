package storage

import (
	"comms/storage/sqlcgen"
	"context"
	"path/filepath"
	"sync"
	"testing"
	"time"
)

func TestOpenWALAndSchema(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "comms.db")
	db, err := Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	defer func() { _ = db.Close() }()

	if err := db.Ping(context.Background()); err != nil {
		t.Fatalf("Ping failed: %v", err)
	}

	var mode string
	if err := db.Read.QueryRow(`PRAGMA journal_mode`).Scan(&mode); err != nil {
		t.Fatalf("read journal_mode: %v", err)
	}
	if mode != "wal" {
		t.Fatalf("expected journal_mode=wal, got %q", mode)
	}

	var fk int
	if err := db.Read.QueryRow(`PRAGMA foreign_keys`).Scan(&fk); err != nil {
		t.Fatalf("read foreign_keys: %v", err)
	}
	if fk != 1 {
		t.Fatalf("expected foreign_keys=1, got %d", fk)
	}

	expectedTables := []string{
		"schema_migrations",
		"dir_academic_years", "dir_users", "dir_study_groups", "dir_enrollments", "dir_schedules",
		"attachments", "channels", "channel_messages", "message_acks", "channel_mutes",
		"threads", "thread_messages", "safety_reports", "notifications", "read_cursors", "user_notification_prefs",
	}
	for _, tbl := range expectedTables {
		var name string
		err := db.Read.QueryRow(`SELECT name FROM sqlite_master WHERE type='table' AND name=?`, tbl).Scan(&name)
		if err != nil {
			t.Fatalf("expected table %q to exist: %v", tbl, err)
		}
	}
}

func TestConcurrentReadWriteNoBusy(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "concurrent.db")
	db, err := Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	defer func() { _ = db.Close() }()

	now := time.Now().UTC().Format(time.RFC3339)
	if _, err := db.Write.Exec(
		`INSERT INTO channels (kind, academic_year_id, study_group_id, title, created_at) VALUES ('homeroom', 1, 7, 'Kelas 7A', ?)`,
		now,
	); err != nil {
		t.Fatalf("insert channel: %v", err)
	}

	var wg sync.WaitGroup
	errs := make(chan error, 32)

	// 4 writers + 8 readers concurrently
	for w := 0; w < 4; w++ {
		wg.Add(1)
		go func(worker int) {
			defer wg.Done()
			for i := 0; i < 10; i++ {
				_, err := db.Write.Exec(
					`INSERT INTO channel_messages (channel_id, sender_user_id, body, created_at) VALUES (1, ?, 'halo', ?)`,
					worker+1, now,
				)
				if err != nil {
					errs <- err
					return
				}
			}
		}(w)
	}

	for r := 0; r < 8; r++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for i := 0; i < 15; i++ {
				var count int
				if err := db.Read.QueryRow(`SELECT COUNT(*) FROM channel_messages WHERE channel_id = 1`).Scan(&count); err != nil {
					errs <- err
					return
				}
			}
		}()
	}

	wg.Wait()
	close(errs)
	for err := range errs {
		t.Fatalf("concurrent SQLite error: %v", err)
	}
}

func TestSQLCQueriesRoundTrip(t *testing.T) {
	dbPath := filepath.Join(t.TempDir(), "sqlc.db")
	db, err := Open(dbPath)
	if err != nil {
		t.Fatalf("Open failed: %v", err)
	}
	defer func() { _ = db.Close() }()

	ctx := context.Background()
	now := time.Now().UTC().Format(time.RFC3339)

	groupID := int64(7)
	schedID := int64(12)
	lessonDate := "2026-12-13"
	reasonCat := "gps_error"
	bannerDate := "2026-12-13"
	note := "Mohon dicek"

	var createdChan sqlcgen.Channel
	var createdMsg sqlcgen.ChannelMessage

	err = db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpsertAcademicYear(ctx, sqlcgen.UpsertAcademicYearParams{
			ID:        1,
			YearLabel: "2026/2027",
			IsActive:  1,
			SyncedAt:  now,
		}); err != nil {
			return err
		}

		ch, err := q.CreateHomeroomChannel(ctx, sqlcgen.CreateHomeroomChannelParams{
			AcademicYearID: 1,
			StudyGroupID:   &groupID,
			Title:          "Kelas 7A",
			CreatedAt:      now,
		})
		if err != nil {
			return err
		}
		createdChan = ch

		msg, err := q.InsertChannelMessage(ctx, sqlcgen.InsertChannelMessageParams{
			ChannelID:     ch.ID,
			SenderUserID:  5,
			Body:          "Hari ini pindah ke Lab Komputer",
			IsPinned:      1,
			IsTodayBanner: 1,
			BannerDate:    &bannerDate,
			CreatedAt:     now,
		})
		if err != nil {
			return err
		}
		createdMsg = msg

		return q.UpsertMessageAck(ctx, sqlcgen.UpsertMessageAckParams{
			MessageID: msg.ID,
			UserID:    41,
			AckedAt:   now,
		})
	})
	if err != nil {
		t.Fatalf("WithTx failed: %v", err)
	}

	activeYear, err := db.ReadQ.GetActiveAcademicYear(ctx)
	if err != nil || activeYear.YearLabel != "2026/2027" {
		t.Fatalf("GetActiveAcademicYear mismatch: err=%v year=%+v", err, activeYear)
	}

	msgs, err := db.ReadQ.ListLatestChannelMessages(ctx, sqlcgen.ListLatestChannelMessagesParams{
		ChannelID: createdChan.ID,
		Limit:     10,
	})
	if err != nil || len(msgs) != 1 || msgs[0].ID != createdMsg.ID {
		t.Fatalf("ListLatestChannelMessages mismatch: err=%v msgs=%+v", err, msgs)
	}

	ackCount, err := db.ReadQ.CountMessageAcks(ctx, createdMsg.ID)
	if err != nil || ackCount != 1 {
		t.Fatalf("CountMessageAcks mismatch: err=%v count=%d", err, ackCount)
	}

	thread, err := db.WriteQ.CreateLessonInquiryThread(ctx, sqlcgen.CreateLessonInquiryThreadParams{
		AcademicYearID: 1,
		StudentUserID:  41,
		StudyGroupID:   groupID,
		RefScheduleID:  &schedID,
		LessonDate:     &lessonDate,
		ReasonCategory: &reasonCat,
		CreatedAt:      now,
	})
	if err != nil || thread.Status != "open" {
		t.Fatalf("CreateLessonInquiryThread mismatch: err=%v thread=%+v", err, thread)
	}

	report, err := db.WriteQ.CreateSafetyReport(ctx, sqlcgen.CreateSafetyReportParams{
		TargetKind:      "channel_message",
		TargetMessageID: createdMsg.ID,
		ReporterUserID:  41,
		ReportedUserID:  5,
		Category:        "inappropriate",
		Note:            &note,
		SnapshotJson:    `{"body":"test"}`,
		RouteScope:      "admin_only",
		CreatedAt:       now,
	})
	if err != nil || report.RouteScope != "admin_only" || report.Status != "open" {
		t.Fatalf("CreateSafetyReport mismatch: err=%v report=%+v", err, report)
	}

	notif, err := db.WriteQ.InsertNotification(ctx, sqlcgen.InsertNotificationParams{
		UserID:      1,
		Tier:        1,
		Kind:        "safety_report",
		RefType:     "safety_report",
		RefID:       report.ID,
		Title:       "Laporan keamanan baru",
		SafePreview: "Ada laporan keamanan baru yang perlu ditinjau",
		CreatedAt:   now,
	})
	if err != nil || notif.Tier != 1 || notif.IsRead != 0 {
		t.Fatalf("InsertNotification mismatch: err=%v notif=%+v", err, notif)
	}
}
