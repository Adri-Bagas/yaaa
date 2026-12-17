package service

import (
	"bytes"
	"comms/hub"
	"comms/protocol"
	"comms/storage/sqlcgen"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"errors"
	"hash"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
)

const MaxFileSize = 5 * 1024 * 1024 // 5 MiB

type uploadInitReq struct {
	ScopeKind    string `json:"scope_kind"` // leave_request | lesson_inquiry | channel
	ScopeID      int64  `json:"scope_id"`
	Filename     string `json:"filename"`
	MimeType     string `json:"mime_type"`
	ByteSize     int64  `json:"byte_size"`
	ExpectedHash string `json:"sha256"`
}

type uploadDoneReq struct {
	UploadID string `json:"upload_id"`
}

type fileDownloadReq struct {
	AttachmentID string `json:"attachment_id"`
}

type uploadSession struct {
	uploadID     [16]byte
	uploadHex    string
	sessionID    string
	uploaderID   int64
	scopeKind    string
	scopeID      int64
	originalName string
	mimeType     string
	expectedSize int64
	expectedHash string
	tempPath     string
	file         *os.File
	hasher       hash.Hash
	received     int64
	nextChunk    uint32
}

type uploadRegistry struct {
	mu       sync.Mutex
	sessions map[[16]byte]*uploadSession
}

func newUploadRegistry() *uploadRegistry {
	return &uploadRegistry{
		sessions: make(map[[16]byte]*uploadSession),
	}
}

func (r *uploadRegistry) cleanupSession(sessionID string) {
	r.mu.Lock()
	var toDelete []*uploadSession
	for id, us := range r.sessions {
		if us.sessionID == sessionID {
			toDelete = append(toDelete, us)
			delete(r.sessions, id)
		}
	}
	r.mu.Unlock()

	for _, us := range toDelete {
		_ = us.file.Close()
		_ = os.Remove(us.tempPath)
	}
}

func (s *Service) initUpload(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[uploadInitReq](f)
	if err != nil {
		return protocol.Frame{}, errCode("invalid_payload", "invalid upload init payload")
	}

	if req.ByteSize <= 0 || req.ByteSize > MaxFileSize {
		return protocol.Frame{}, errCode("file_too_large", "file size must be between 1 byte and 5 MB")
	}
	expectedHash := strings.ToLower(strings.TrimSpace(req.ExpectedHash))
	if len(expectedHash) != 64 {
		return protocol.Frame{}, errCode("invalid_sha256", "sha256 must be a 64-char hex digest")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}

	mime := strings.ToLower(strings.TrimSpace(req.MimeType))
	switch req.ScopeKind {
	case "lesson_inquiry":
		if !scope.IsStudent() {
			return protocol.Frame{}, errCode("teacher_attachment_forbidden", "only students may upload images in lesson inquiries")
		}
		if mime != "image/jpeg" && mime != "image/png" {
			return protocol.Frame{}, errCode("invalid_mime", "lesson inquiries only accept image/jpeg or image/png")
		}
	case "leave_request":
		if !scope.IsStudent() {
			return protocol.Frame{}, errCode("teacher_attachment_forbidden", "only students may upload leave request proofs")
		}
		if mime != "application/pdf" && mime != "image/jpeg" && mime != "image/png" {
			return protocol.Frame{}, errCode("invalid_mime", "leave requests accept PDF, JPG, or PNG")
		}
	case "channel":
		if req.ScopeID <= 0 {
			return protocol.Frame{}, errCode("invalid_payload", "scope_id is required for channel uploads")
		}
		ch, err := s.db.ReadQ.GetChannelByID(ctx, req.ScopeID)
		if err != nil {
			return protocol.Frame{}, errCode("channel_not_found", "channel not found")
		}
		canMod, err := scope.CanModerateChannel(ctx, s.db.ReadQ, ch)
		if err != nil {
			return protocol.Frame{}, err
		}
		if !canMod {
			return protocol.Frame{}, errCode("student_attachment_forbidden", "only teachers or TU may attach files in channels")
		}
		if mime != "application/pdf" && mime != "image/jpeg" && mime != "image/png" {
			return protocol.Frame{}, errCode("invalid_mime", "channels accept PDF, JPG, or PNG")
		}
	default:
		return protocol.Frame{}, errCode("invalid_scope", "unsupported upload scope_kind")
	}

	if err := os.MkdirAll(s.cfg.UploadDir, 0o755); err != nil {
		return protocol.Frame{}, err
	}

	var rawID [16]byte
	if _, err := rand.Read(rawID[:]); err != nil {
		return protocol.Frame{}, err
	}
	idHex := hex.EncodeToString(rawID[:])

	tmpFile, err := os.CreateTemp(s.cfg.UploadDir, "upload-*.tmp")
	if err != nil {
		return protocol.Frame{}, err
	}

	origName := filepath.Base(strings.TrimSpace(req.Filename))
	if origName == "" || origName == "." {
		origName = "attachment"
	}

	us := &uploadSession{
		uploadID:     rawID,
		uploadHex:    idHex,
		sessionID:    c.SessionID,
		uploaderID:   scope.UserID,
		scopeKind:    req.ScopeKind,
		scopeID:      req.ScopeID,
		originalName: origName,
		mimeType:     mime,
		expectedSize: req.ByteSize,
		expectedHash: expectedHash,
		tempPath:     tmpFile.Name(),
		file:         tmpFile,
		hasher:       sha256.New(),
	}

	s.uploads.mu.Lock()
	s.uploads.sessions[rawID] = us
	s.uploads.mu.Unlock()

	return protocol.NewJSONFrame(protocol.OpFileUploadInit, protocol.FlagResponse, f.RequestID, map[string]any{
		"upload_id":  idHex,
		"chunk_size": protocol.MaxChunkData,
	})
}

func (s *Service) handleUploadChunk(_ context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	chunk, err := protocol.DecodeChunk(f.Payload)
	if err != nil {
		return protocol.Frame{}, errCode("invalid_chunk", "malformed binary chunk")
	}

	s.uploads.mu.Lock()
	us, ok := s.uploads.sessions[chunk.UploadID]
	if !ok || us.sessionID != c.SessionID {
		s.uploads.mu.Unlock()
		return protocol.Frame{}, errCode("upload_not_found", "upload session not found")
	}
	if chunk.ChunkIndex != us.nextChunk {
		s.uploads.mu.Unlock()
		return protocol.Frame{}, errCode("unexpected_chunk_index", "chunks must arrive in sequential order")
	}
	if us.received+int64(len(chunk.Data)) > us.expectedSize {
		s.uploads.mu.Unlock()
		return protocol.Frame{}, errCode("file_too_large", "uploaded bytes exceed declared byte_size")
	}

	if _, err := us.file.Write(chunk.Data); err != nil {
		s.uploads.mu.Unlock()
		return protocol.Frame{}, err
	}
	_, _ = us.hasher.Write(chunk.Data)
	us.received += int64(len(chunk.Data))
	us.nextChunk++
	received := us.received
	s.uploads.mu.Unlock()

	return protocol.NewJSONFrame(protocol.OpFileUploadChunk, protocol.FlagResponse, f.RequestID, map[string]any{
		"chunk_index": chunk.ChunkIndex,
		"received":    received,
	})
}

func (s *Service) finalizeUpload(ctx context.Context, c *hub.Client, f protocol.Frame) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[uploadDoneReq](f)
	if err != nil || strings.TrimSpace(req.UploadID) == "" {
		return protocol.Frame{}, errCode("invalid_payload", "upload_id is required")
	}

	rawBytes, err := hex.DecodeString(strings.TrimSpace(req.UploadID))
	if err != nil || len(rawBytes) != 16 {
		return protocol.Frame{}, errCode("invalid_upload_id", "invalid upload_id")
	}
	var uid [16]byte
	copy(uid[:], rawBytes)

	s.uploads.mu.Lock()
	us, ok := s.uploads.sessions[uid]
	if !ok || us.sessionID != c.SessionID {
		s.uploads.mu.Unlock()
		return protocol.Frame{}, errCode("upload_not_found", "upload session not found")
	}
	delete(s.uploads.sessions, uid)
	s.uploads.mu.Unlock()

	cleanupTemp := func() {
		_ = us.file.Close()
		_ = os.Remove(us.tempPath)
	}

	if us.received != us.expectedSize {
		cleanupTemp()
		return protocol.Frame{}, errCode("incomplete_upload", "uploaded size does not match declared byte_size")
	}

	actualHash := hex.EncodeToString(us.hasher.Sum(nil))
	if actualHash != us.expectedHash {
		cleanupTemp()
		return protocol.Frame{}, errCode("checksum_mismatch", "SHA-256 verification failed")
	}

	if _, err := us.file.Seek(0, io.SeekStart); err != nil {
		cleanupTemp()
		return protocol.Frame{}, err
	}
	var magic [8]byte
	n, _ := io.ReadFull(us.file, magic[:])
	if !matchesMagicBytes(us.mimeType, magic[:n]) {
		cleanupTemp()
		return protocol.Frame{}, errCode("invalid_file_content", "file magic bytes do not match declared mime_type")
	}
	_ = us.file.Close()

	ext := extForMime(us.mimeType)
	storedName := us.uploadHex + ext
	finalPath := filepath.Join(s.cfg.UploadDir, storedName)
	if err := os.Rename(us.tempPath, finalPath); err != nil {
		_ = os.Remove(us.tempPath)
		return protocol.Frame{}, err
	}

	att, err := s.db.WriteQ.InsertAttachment(ctx, sqlcgen.InsertAttachmentParams{
		ID:             us.uploadHex,
		UploaderUserID: us.uploaderID,
		ScopeKind:      us.scopeKind,
		ScopeID:        us.scopeID,
		OriginalName:   us.originalName,
		StoredName:     storedName,
		MimeType:       us.mimeType,
		ByteSize:       us.received,
		Sha256:         actualHash,
		CreatedAt:      s.nowISO(),
	})
	if err != nil {
		_ = os.Remove(finalPath)
		return protocol.Frame{}, err
	}

	return protocol.NewJSONFrame(protocol.OpFileUploadDone, protocol.FlagResponse, f.RequestID, map[string]any{
		"attachment": att,
	})
}

func (s *Service) downloadFile(
	ctx context.Context,
	c *hub.Client,
	f protocol.Frame,
	sendFrame func(protocol.Frame) error,
) (protocol.Frame, error) {
	req, err := protocol.DecodeJSON[fileDownloadReq](f)
	if err != nil || strings.TrimSpace(req.AttachmentID) == "" {
		return protocol.Frame{}, errCode("invalid_payload", "attachment_id is required")
	}

	scope, err := s.loadActiveScope(ctx, c.UserID)
	if err != nil {
		return protocol.Frame{}, err
	}
	att, err := s.db.ReadQ.GetAttachmentByID(ctx, strings.TrimSpace(req.AttachmentID))
	if errors.Is(err, sql.ErrNoRows) {
		return protocol.Frame{}, errCode("attachment_not_found", "attachment not found")
	}
	if err != nil {
		return protocol.Frame{}, err
	}

	if att.IsQuarantined != 0 && !scope.IsAdminOrStaff() && !scope.IsHomeroom() {
		return protocol.Frame{}, errCode("attachment_quarantined", "attachment is quarantined pending safety review")
	}

	// Verify caller may access the attachment's scope
	switch att.ScopeKind {
	case "channel":
		ch, err := s.db.ReadQ.GetChannelByID(ctx, att.ScopeID)
		if err != nil || !scope.CanReadChannel(ch) {
			return protocol.Frame{}, errCode("forbidden", "cannot access this attachment")
		}
	case "leave_request", "lesson_inquiry":
		if att.UploaderUserID != scope.UserID && !scope.IsAdminOrStaff() {
			if att.ScopeID > 0 {
				th, err := s.db.ReadQ.GetThreadByID(ctx, att.ScopeID)
				if err != nil {
					return protocol.Frame{}, errCode("forbidden", "cannot access this attachment")
				}
				canRead, _, err := s.checkThreadAccess(ctx, s.db.ReadQ, scope, th)
				if err != nil || !canRead {
					return protocol.Frame{}, errCode("forbidden", "cannot access this attachment")
				}
			} else if !scope.IsTeacher() && !scope.IsHomeroom() {
				return protocol.Frame{}, errCode("forbidden", "cannot access this attachment")
			}
		}
	}

	safePath := filepath.Join(s.cfg.UploadDir, filepath.Base(att.StoredName))
	file, err := os.Open(safePath)
	if err != nil {
		if errors.Is(err, os.ErrNotExist) {
			return protocol.Frame{}, errCode("file_missing", "attachment file missing on disk")
		}
		return protocol.Frame{}, err
	}
	defer func() { _ = file.Close() }()

	var rawID [16]byte
	if b, decErr := hex.DecodeString(att.ID); decErr == nil && len(b) == 16 {
		copy(rawID[:], b)
	}

	buf := make([]byte, protocol.MaxChunkData)
	var chunkIdx uint32
	for {
		n, readErr := file.Read(buf)
		if n > 0 {
			chunkPayload, encErr := protocol.EncodeChunk(protocol.ChunkPayload{
				UploadID:   rawID,
				ChunkIndex: chunkIdx,
				Data:       buf[:n],
			})
			if encErr != nil {
				return protocol.Frame{}, encErr
			}
			if sendFrame != nil {
				if sendErr := sendFrame(protocol.Frame{
					Version:   protocol.ProtocolVersion,
					Opcode:    protocol.OpFileDownloadChunk,
					Flags:     protocol.FlagResponse | protocol.FlagBinary,
					RequestID: f.RequestID,
					Payload:   chunkPayload,
				}); sendErr != nil {
					return protocol.Frame{}, sendErr
				}
			}
			chunkIdx++
		}
		if errors.Is(readErr, io.EOF) {
			break
		}
		if readErr != nil {
			return protocol.Frame{}, readErr
		}
	}

	return protocol.NewJSONFrame(protocol.OpFileDownloadReq, protocol.FlagResponse, f.RequestID, map[string]any{
		"attachment_id": att.ID,
		"original_name": att.OriginalName,
		"mime_type":     att.MimeType,
		"byte_size":     att.ByteSize,
		"sha256":        att.Sha256,
		"total_chunks":  chunkIdx,
	})
}

func matchesMagicBytes(mime string, header []byte) bool {
	switch mime {
	case "image/jpeg":
		return len(header) >= 3 && header[0] == 0xFF && header[1] == 0xD8 && header[2] == 0xFF
	case "image/png":
		return len(header) >= 8 && bytes.Equal(header[:8], []byte{0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A})
	case "application/pdf":
		return len(header) >= 5 && bytes.Equal(header[:5], []byte("%PDF-"))
	default:
		return false
	}
}

func extForMime(mime string) string {
	switch mime {
	case "image/jpeg":
		return ".jpg"
	case "image/png":
		return ".png"
	case "application/pdf":
		return ".pdf"
	default:
		return ".bin"
	}
}
