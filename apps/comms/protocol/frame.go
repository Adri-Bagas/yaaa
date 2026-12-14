package protocol

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"errors"
	"fmt"
	"io"
)

var (
	ErrInvalidMagic       = errors.New("protocol: invalid frame magic")
	ErrUnsupportedVersion = errors.New("protocol: unsupported protocol version")
	ErrPayloadTooLarge    = errors.New("protocol: payload exceeds maximum size")
	ErrInvalidChunk       = errors.New("protocol: invalid binary chunk payload")
)

// Frame represents a single HKC1 length-prefixed TCP message.
type Frame struct {
	Version   uint8
	Opcode    uint16
	Flags     uint8
	RequestID uint32
	Payload   []byte
}

// ErrorPayload is the standard JSON body for OpError and OpAuthErr frames.
type ErrorPayload struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// ChunkPayload represents the binary payload of OpFileUploadChunk / OpFileDownloadChunk.
type ChunkPayload struct {
	UploadID   [16]byte
	ChunkIndex uint32
	Data       []byte
}

// EncodeFrame serializes f into a single Big-Endian HKC1 wire buffer.
func EncodeFrame(f Frame) ([]byte, error) {
	if len(f.Payload) > MaxTCPPayload {
		return nil, fmt.Errorf("%w: %d > %d", ErrPayloadTooLarge, len(f.Payload), MaxTCPPayload)
	}
	ver := f.Version
	if ver == 0 {
		ver = ProtocolVersion
	}

	buf := make([]byte, TCPHeaderSize+len(f.Payload))
	copy(buf[0:4], TCPMagic[:])
	buf[4] = ver
	binary.BigEndian.PutUint16(buf[5:7], f.Opcode)
	buf[7] = f.Flags
	binary.BigEndian.PutUint32(buf[8:12], f.RequestID)
	binary.BigEndian.PutUint32(buf[12:16], uint32(len(f.Payload)))
	copy(buf[16:], f.Payload)
	return buf, nil
}

// WriteFrame writes a complete HKC1 frame atomically to w.
func WriteFrame(w io.Writer, f Frame) error {
	buf, err := EncodeFrame(f)
	if err != nil {
		return err
	}
	_, err = w.Write(buf)
	return err
}

// ReadFrame reads one complete HKC1 frame from r, safely handling partial reads and sticky packets.
func ReadFrame(r io.Reader) (Frame, error) {
	var hdr [TCPHeaderSize]byte
	if _, err := io.ReadFull(r, hdr[:]); err != nil {
		return Frame{}, err
	}

	if !bytes.Equal(hdr[0:4], TCPMagic[:]) {
		return Frame{}, ErrInvalidMagic
	}
	ver := hdr[4]
	if ver != ProtocolVersion {
		return Frame{}, fmt.Errorf("%w: %d", ErrUnsupportedVersion, ver)
	}

	opcode := binary.BigEndian.Uint16(hdr[5:7])
	flags := hdr[7]
	reqID := binary.BigEndian.Uint32(hdr[8:12])
	payloadLen := binary.BigEndian.Uint32(hdr[12:16])

	if payloadLen > MaxTCPPayload {
		return Frame{}, fmt.Errorf("%w: %d > %d", ErrPayloadTooLarge, payloadLen, MaxTCPPayload)
	}

	payload := make([]byte, payloadLen)
	if payloadLen > 0 {
		if _, err := io.ReadFull(r, payload); err != nil {
			return Frame{}, err
		}
	}

	return Frame{
		Version:   ver,
		Opcode:    opcode,
		Flags:     flags,
		RequestID: reqID,
		Payload:   payload,
	}, nil
}

// NewJSONFrame marshals v as JSON into an HKC1 Frame.
func NewJSONFrame(opcode uint16, flags uint8, reqID uint32, v any) (Frame, error) {
	var data []byte
	if v != nil {
		var err error
		data, err = json.Marshal(v)
		if err != nil {
			return Frame{}, err
		}
	}
	if len(data) > MaxTCPPayload {
		return Frame{}, fmt.Errorf("%w: %d > %d", ErrPayloadTooLarge, len(data), MaxTCPPayload)
	}
	return Frame{
		Version:   ProtocolVersion,
		Opcode:    opcode,
		Flags:     flags,
		RequestID: reqID,
		Payload:   data,
	}, nil
}

// NewErrorFrame constructs a standard JSON error response frame.
func NewErrorFrame(reqID uint32, code, message string) Frame {
	f, err := NewJSONFrame(OpError, FlagResponse|FlagError, reqID, ErrorPayload{
		Code:    code,
		Message: message,
	})
	if err != nil {
		return Frame{
			Version:   ProtocolVersion,
			Opcode:    OpError,
			Flags:     FlagResponse | FlagError,
			RequestID: reqID,
			Payload:   []byte(`{"code":"internal_error","message":"failed to encode error"}`),
		}
	}
	return f
}

// DecodeJSON unmarshals a frame's JSON payload into T.
func DecodeJSON[T any](f Frame) (T, error) {
	var out T
	if len(f.Payload) == 0 {
		return out, errors.New("protocol: empty JSON payload")
	}
	err := json.Unmarshal(f.Payload, &out)
	return out, err
}

// EncodeChunk packs UploadID, Big-Endian ChunkIndex, and raw chunk bytes.
func EncodeChunk(c ChunkPayload) ([]byte, error) {
	if len(c.Data) > MaxChunkData {
		return nil, fmt.Errorf("%w: chunk data %d > %d", ErrPayloadTooLarge, len(c.Data), MaxChunkData)
	}
	buf := make([]byte, ChunkHeaderSize+len(c.Data))
	copy(buf[0:16], c.UploadID[:])
	binary.BigEndian.PutUint32(buf[16:20], c.ChunkIndex)
	copy(buf[20:], c.Data)
	return buf, nil
}

// DecodeChunk unpacks a binary chunk payload into ChunkPayload.
func DecodeChunk(raw []byte) (ChunkPayload, error) {
	if len(raw) < ChunkHeaderSize {
		return ChunkPayload{}, ErrInvalidChunk
	}
	dataLen := len(raw) - ChunkHeaderSize
	if dataLen > MaxChunkData {
		return ChunkPayload{}, fmt.Errorf("%w: chunk data %d > %d", ErrPayloadTooLarge, dataLen, MaxChunkData)
	}
	var out ChunkPayload
	copy(out.UploadID[:], raw[0:16])
	out.ChunkIndex = binary.BigEndian.Uint32(raw[16:20])
	out.Data = make([]byte, dataLen)
	copy(out.Data, raw[20:])
	return out, nil
}
