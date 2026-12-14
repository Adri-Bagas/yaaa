package protocol

import (
	"bytes"
	"errors"
	"io"
	"testing"
)

type oneByteReader struct {
	data []byte
	pos  int
}

func (r *oneByteReader) Read(p []byte) (int, error) {
	if r.pos >= len(r.data) {
		return 0, io.EOF
	}
	p[0] = r.data[r.pos]
	r.pos++
	return 1, nil
}

func TestFrameWireBytesBigEndian(t *testing.T) {
	payload := []byte(`{"channel_id":7}`)
	f := Frame{
		Version:   ProtocolVersion,
		Opcode:    OpChannelMsgSend,
		Flags:     FlagNone,
		RequestID: 42,
		Payload:   payload,
	}

	raw, err := EncodeFrame(f)
	if err != nil {
		t.Fatalf("EncodeFrame failed: %v", err)
	}

	wantHeader := []byte{
		0x48, 0x4B, 0x43, 0x31, // "HKC1"
		0x01,       // Version 1
		0x01, 0x05, // Opcode 0x0105 Big-Endian
		0x00,                   // Flags
		0x00, 0x00, 0x00, 0x2A, // RequestID 42 Big-Endian
		0x00, 0x00, 0x00, byte(len(payload)), // PayloadLen Big-Endian
	}
	if !bytes.Equal(raw[:TCPHeaderSize], wantHeader) {
		t.Fatalf("header mismatch:\n got: % X\nwant: % X", raw[:TCPHeaderSize], wantHeader)
	}
	if !bytes.Equal(raw[TCPHeaderSize:], payload) {
		t.Fatalf("payload mismatch: got %q want %q", raw[TCPHeaderSize:], payload)
	}
}

func TestReadFrameStickyAndPartial(t *testing.T) {
	f1, err := NewJSONFrame(OpPing, FlagNone, 1, map[string]string{"a": "1"})
	if err != nil {
		t.Fatal(err)
	}
	f2, err := NewJSONFrame(OpPong, FlagResponse, 1, map[string]string{"b": "2"})
	if err != nil {
		t.Fatal(err)
	}

	var stream bytes.Buffer
	if err := WriteFrame(&stream, f1); err != nil {
		t.Fatal(err)
	}
	if err := WriteFrame(&stream, f2); err != nil {
		t.Fatal(err)
	}

	// Simulate 1-byte TCP fragmentation + sticky packet stream.
	r := &oneByteReader{data: stream.Bytes()}

	got1, err := ReadFrame(r)
	if err != nil {
		t.Fatalf("ReadFrame 1 failed: %v", err)
	}
	got2, err := ReadFrame(r)
	if err != nil {
		t.Fatalf("ReadFrame 2 failed: %v", err)
	}

	if got1.Opcode != OpPing || got1.RequestID != 1 {
		t.Fatalf("unexpected frame 1: %+v", got1)
	}
	if got2.Opcode != OpPong || got2.Flags != FlagResponse {
		t.Fatalf("unexpected frame 2: %+v", got2)
	}
}

func TestReadFrameValidation(t *testing.T) {
	// Invalid magic
	badMagic := make([]byte, TCPHeaderSize)
	copy(badMagic[:4], "NOPE")
	if _, err := ReadFrame(bytes.NewReader(badMagic)); !errors.Is(err, ErrInvalidMagic) {
		t.Fatalf("expected ErrInvalidMagic, got %v", err)
	}

	// Unsupported version
	badVer := []byte{'H', 'K', 'C', '1', 0x02, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0}
	if _, err := ReadFrame(bytes.NewReader(badVer)); !errors.Is(err, ErrUnsupportedVersion) {
		t.Fatalf("expected ErrUnsupportedVersion, got %v", err)
	}

	// Payload too large
	tooBig := []byte{'H', 'K', 'C', '1', 0x01, 0, 1, 0, 0, 0, 0, 1, 0x00, 0x01, 0x00, 0x01} // 65537
	if _, err := ReadFrame(bytes.NewReader(tooBig)); !errors.Is(err, ErrPayloadTooLarge) {
		t.Fatalf("expected ErrPayloadTooLarge, got %v", err)
	}
}

func TestChunkRoundTrip(t *testing.T) {
	var id [16]byte
	for i := range id {
		id[i] = byte(i + 1)
	}
	in := ChunkPayload{
		UploadID:   id,
		ChunkIndex: 7,
		Data:       []byte{0xFF, 0xD8, 0xFF, 0xE0},
	}

	encoded, err := EncodeChunk(in)
	if err != nil {
		t.Fatal(err)
	}
	out, err := DecodeChunk(encoded)
	if err != nil {
		t.Fatal(err)
	}
	if out.UploadID != in.UploadID || out.ChunkIndex != 7 || !bytes.Equal(out.Data, in.Data) {
		t.Fatalf("chunk round-trip mismatch: %+v", out)
	}
}

func TestUDPDatagramWireAndLimits(t *testing.T) {
	d, err := NewJSONDatagram(OpUDPTyping, FlagNone, UDPTypingPayload{
		SID:     "a8f3c910e4b17d02",
		Scope:   "channel",
		ScopeID: 7,
		Typing:  true,
		TS:      1700000000,
	})
	if err != nil {
		t.Fatal(err)
	}

	raw, err := EncodeDatagram(d)
	if err != nil {
		t.Fatal(err)
	}
	if string(raw[0:4]) != "HKU1" || raw[4] != ProtocolVersion {
		t.Fatalf("unexpected UDP header: % X", raw[:UDPHeaderSize])
	}

	decoded, err := DecodeDatagram(raw)
	if err != nil {
		t.Fatalf("DecodeDatagram failed: %v", err)
	}
	if decoded.Opcode != OpUDPTyping || !bytes.Equal(decoded.Payload, d.Payload) {
		t.Fatalf("decoded UDP mismatch: %+v", decoded)
	}

	// Oversized payload
	if _, err := EncodeDatagram(Datagram{Opcode: OpUDPHeartbeat, Payload: make([]byte, MaxUDPPayload+1)}); !errors.Is(err, ErrPayloadTooLarge) {
		t.Fatalf("expected ErrPayloadTooLarge, got %v", err)
	}
}
