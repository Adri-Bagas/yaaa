package protocol

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
)

// Datagram represents one HKU1 unicast UDP packet (max 1024 bytes total).
type Datagram struct {
	Version uint8
	Opcode  uint16
	Flags   uint8
	Payload []byte
}

// UDPTypingPayload is sent over unicast UDP for ephemeral typing indicators.
type UDPTypingPayload struct {
	SID     string `json:"sid"`
	Scope   string `json:"scope"`
	ScopeID int64  `json:"scope_id"`
	Typing  bool   `json:"typing"`
	TS      int64  `json:"ts"`
}

// UDPHeartbeatPayload is sent over unicast UDP to keep presence fresh.
type UDPHeartbeatPayload struct {
	SID string `json:"sid"`
	TS  int64  `json:"ts"`
}

// EncodeDatagram serializes d into a 10-byte Big-Endian HKU1 datagram.
func EncodeDatagram(d Datagram) ([]byte, error) {
	if len(d.Payload) > MaxUDPPayload {
		return nil, fmt.Errorf("%w: %d > %d", ErrPayloadTooLarge, len(d.Payload), MaxUDPPayload)
	}
	ver := d.Version
	if ver == 0 {
		ver = ProtocolVersion
	}

	buf := make([]byte, UDPHeaderSize+len(d.Payload))
	copy(buf[0:4], UDPMagic[:])
	buf[4] = ver
	binary.BigEndian.PutUint16(buf[5:7], d.Opcode)
	buf[7] = d.Flags
	binary.BigEndian.PutUint16(buf[8:10], uint16(len(d.Payload)))
	copy(buf[10:], d.Payload)
	return buf, nil
}

// NewJSONDatagram marshals v as JSON into an HKU1 Datagram.
func NewJSONDatagram(opcode uint16, flags uint8, v any) (Datagram, error) {
	var data []byte
	if v != nil {
		var err error
		data, err = json.Marshal(v)
		if err != nil {
			return Datagram{}, err
		}
	}
	if len(data) > MaxUDPPayload {
		return Datagram{}, fmt.Errorf("%w: %d > %d", ErrPayloadTooLarge, len(data), MaxUDPPayload)
	}
	return Datagram{
		Version: ProtocolVersion,
		Opcode:  opcode,
		Flags:   flags,
		Payload: data,
	}, nil
}

// DecodeDatagram parses raw UDP bytes into a validated HKU1 Datagram.
func DecodeDatagram(raw []byte) (Datagram, error) {
	if len(raw) < UDPHeaderSize {
		return Datagram{}, ErrInvalidMagic
	}
	if len(raw) > MaxUDPDatagram {
		return Datagram{}, fmt.Errorf("%w: datagram %d > %d", ErrPayloadTooLarge, len(raw), MaxUDPDatagram)
	}
	if !bytes.Equal(raw[0:4], UDPMagic[:]) {
		return Datagram{}, ErrInvalidMagic
	}
	ver := raw[4]
	if ver != ProtocolVersion {
		return Datagram{}, fmt.Errorf("%w: %d", ErrUnsupportedVersion, ver)
	}

	opcode := binary.BigEndian.Uint16(raw[5:7])
	flags := raw[7]
	payloadLen := int(binary.BigEndian.Uint16(raw[8:10]))
	if payloadLen > MaxUDPPayload || payloadLen != len(raw)-UDPHeaderSize {
		return Datagram{}, ErrInvalidChunk
	}

	payload := make([]byte, payloadLen)
	copy(payload, raw[UDPHeaderSize:])
	return Datagram{
		Version: ver,
		Opcode:  opcode,
		Flags:   flags,
		Payload: payload,
	}, nil
}
