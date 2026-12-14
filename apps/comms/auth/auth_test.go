package auth

import (
	"comms/storage"
	"comms/storage/sqlcgen"
	"context"
	"errors"
	"path/filepath"
	"testing"
	"time"
)

func TestVerifyHS256(t *testing.T) {
	secret := "super-secret-jwt"
	now := time.Now().Unix()

	tok := SignHS256(Claims{Sub: 41, Dev: 9, Iat: now, Exp: now + 3600}, secret)
	got, err := VerifyHS256(tok, secret)
	if err != nil {
		t.Fatalf("VerifyHS256 failed: %v", err)
	}
	if got.Sub != 41 || got.Dev != 9 {
		t.Fatalf("unexpected claims: %+v", got)
	}

	if _, err := VerifyHS256(tok, "wrong-secret"); !errors.Is(err, ErrInvalidToken) {
		t.Fatalf("expected ErrInvalidToken, got %v", err)
	}

	expired := SignHS256(Claims{Sub: 41, Exp: now - 10}, secret)
	if _, err := VerifyHS256(expired, secret); !errors.Is(err, ErrTokenExpired) {
		t.Fatalf("expected ErrTokenExpired, got %v", err)
	}

	if _, err := VerifyHS256("not.a.jwt", secret); !errors.Is(err, ErrInvalidToken) {
		t.Fatalf("expected ErrInvalidToken for malformed token, got %v", err)
	}
}

func TestLoadScopeAndPermissions(t *testing.T) {
	db, err := storage.Open(filepath.Join(t.TempDir(), "auth.db"))
	if err != nil {
		t.Fatalf("storage.Open failed: %v", err)
	}
	defer func() { _ = db.Close() }()

	ctx := context.Background()
	now := time.Now().UTC().Format(time.RFC3339)

	stuID := int64(41)
	waliTeacherID := int64(5)
	mathTeacherID := int64(6)

	err = db.WithTx(ctx, func(q *sqlcgen.Queries) error {
		if err := q.UpsertAcademicYear(ctx, sqlcgen.UpsertAcademicYearParams{
			ID: 1, YearLabel: "2026/2027", IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 41, Name: "Siti Aminah", RolesJson: `["student"]`, StudentID: &stuID, IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 5, Name: "Bu Sari", RolesJson: `["teacher"]`, TeacherID: &waliTeacherID, IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 6, Name: "Pak Budi", RolesJson: `["teacher"]`, TeacherID: &mathTeacherID, IsActive: 1, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertUser(ctx, sqlcgen.UpsertUserParams{
			UserID: 99, Name: "Nonaktif", RolesJson: `["student"]`, IsActive: 0, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertStudyGroup(ctx, sqlcgen.UpsertStudyGroupParams{
			ID: 7, AcademicYearID: 1, Name: "7A", GradeLevel: 7, HomeroomTeacherID: &waliTeacherID, IsDeleted: 0, SyncedAt: now,
		}); err != nil {
			return err
		}
		if err := q.UpsertEnrollment(ctx, sqlcgen.UpsertEnrollmentParams{
			ID: 1, StudentID: stuID, StudyGroupID: 7, AcademicYearID: 1, Status: "active", SyncedAt: now,
		}); err != nil {
			return err
		}
		return q.UpsertSchedule(ctx, sqlcgen.UpsertScheduleParams{
			ID: 12, StudyGroupID: 7, SubjectID: 3, SubjectName: "Matematika", TeacherID: mathTeacherID,
			DayOfWeek: 1, StartTime: "07:00", EndTime: "07:40", IsDeleted: 0, SyncedAt: now,
		})
	})
	if err != nil {
		t.Fatalf("seed failed: %v", err)
	}

	// Inactive user rejected
	if _, err := LoadScope(ctx, db.ReadQ, 99); !errors.Is(err, ErrUserInactive) {
		t.Fatalf("expected ErrUserInactive, got %v", err)
	}
	// Missing user rejected
	if _, err := LoadScope(ctx, db.ReadQ, 999); !errors.Is(err, ErrUserNotFound) {
		t.Fatalf("expected ErrUserNotFound, got %v", err)
	}

	// Wali gets derived homeroom role
	waliScope, err := LoadScope(ctx, db.ReadQ, 5)
	if err != nil {
		t.Fatalf("LoadScope wali: %v", err)
	}
	if !waliScope.IsTeacher() || !waliScope.IsHomeroom() || !waliScope.HomeroomOf(7) {
		t.Fatalf("expected waliScope to have teacher+homeroom on group 7, got %+v", waliScope)
	}
	if ok, err := waliScope.ManagesSchedule(ctx, db.ReadQ, 12); err != nil || !ok {
		t.Fatalf("wali should manage schedule 12 in their group: ok=%v err=%v", ok, err)
	}

	// Student scope & channel permissions
	stuScope, err := LoadScope(ctx, db.ReadQ, 41)
	if err != nil {
		t.Fatalf("LoadScope student: %v", err)
	}
	if !stuScope.IsStudent() || stuScope.StudentGroupID == nil || *stuScope.StudentGroupID != 7 {
		t.Fatalf("unexpected student scope: %+v", stuScope)
	}
	grp7 := int64(7)
	grp8 := int64(8)
	if !stuScope.CanReadChannel(sqlcgen.Channel{Kind: "homeroom", StudyGroupID: &grp7}) {
		t.Fatal("student should read own homeroom channel")
	}
	if stuScope.CanReadChannel(sqlcgen.Channel{Kind: "homeroom", StudyGroupID: &grp8}) {
		t.Fatal("student must NOT read other class channel")
	}
}
