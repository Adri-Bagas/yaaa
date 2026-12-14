#![allow(dead_code)]

use serde::Serialize;
use serde_json::Value;
use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};

pub const TCP_MAGIC: [u8; 4] = *b"HKC1";
pub const UDP_MAGIC: [u8; 4] = *b"HKU1";
pub const PROTOCOL_VERSION: u8 = 0x01;

pub const TCP_HEADER_SIZE: usize = 16;
pub const MAX_TCP_PAYLOAD: usize = 65536; // 64 KiB
pub const UDP_HEADER_SIZE: usize = 10;
pub const MAX_UDP_DATAGRAM: usize = 1024;
pub const MAX_UDP_PAYLOAD: usize = MAX_UDP_DATAGRAM - UDP_HEADER_SIZE; // 1014 bytes
pub const CHUNK_HEADER_SIZE: usize = 20; // 16-byte UploadID + 4-byte ChunkIndex
pub const MAX_CHUNK_DATA: usize = 32768; // 32 KiB

pub const FLAG_NONE: u8 = 0x00;
pub const FLAG_BINARY: u8 = 0x01;
pub const FLAG_RESPONSE: u8 = 0x02;
pub const FLAG_ERROR: u8 = 0x04;

// 0x00xx Session & Auth
pub const OP_AUTH_HELLO: u16 = 0x0001;
pub const OP_AUTH_OK: u16 = 0x0002;
pub const OP_AUTH_ERR: u16 = 0x0003;
pub const OP_PING: u16 = 0x0004;
pub const OP_PONG: u16 = 0x0005;
pub const OP_LOGOUT: u16 = 0x0006;
pub const OP_ERROR: u16 = 0x00FF;

// 0x01xx Pillar 2: Channels
pub const OP_CHANNEL_LIST_REQ: u16 = 0x0101;
pub const OP_CHANNEL_LIST_RES: u16 = 0x0102;
pub const OP_CHANNEL_HISTORY_REQ: u16 = 0x0103;
pub const OP_CHANNEL_HISTORY_RES: u16 = 0x0104;
pub const OP_CHANNEL_MSG_SEND: u16 = 0x0105;
pub const OP_CHANNEL_MSG_EVENT: u16 = 0x0106;
pub const OP_CHANNEL_PIN_SET: u16 = 0x0107;
pub const OP_CHANNEL_ACK_SEND: u16 = 0x0108;
pub const OP_CHANNEL_MOD_ACTION: u16 = 0x0109;

// 0x02xx Pillar 1: Contextual Threads
pub const OP_THREAD_LIST_REQ: u16 = 0x0201;
pub const OP_THREAD_LIST_RES: u16 = 0x0202;
pub const OP_INQUIRY_OPEN_REQ: u16 = 0x0203;
pub const OP_THREAD_HISTORY_REQ: u16 = 0x0204;
pub const OP_THREAD_HISTORY_RES: u16 = 0x0205;
pub const OP_THREAD_MSG_SEND: u16 = 0x0206;
pub const OP_THREAD_MSG_EVENT: u16 = 0x0207;
pub const OP_THREAD_FLAG_CLARIFY: u16 = 0x0208;
pub const OP_THREAD_CLOSE_NO_CHANGE: u16 = 0x0209;
pub const OP_THREAD_STATE_EVENT: u16 = 0x020A;

// 0x03xx Chunked Binary File/Image Transfer
pub const OP_FILE_UPLOAD_INIT: u16 = 0x0301;
pub const OP_FILE_UPLOAD_CHUNK: u16 = 0x0302;
pub const OP_FILE_UPLOAD_DONE: u16 = 0x0303;
pub const OP_FILE_DOWNLOAD_REQ: u16 = 0x0304;
pub const OP_FILE_DOWNLOAD_CHUNK: u16 = 0x0305;

// 0x04xx Safety Reports
pub const OP_REPORT_CREATE: u16 = 0x0401;
pub const OP_REPORT_LIST_REQ: u16 = 0x0402;
pub const OP_REPORT_LIST_RES: u16 = 0x0403;
pub const OP_REPORT_RESOLVE: u16 = 0x0404;
pub const OP_REPORT_ALERT_EVENT: u16 = 0x0405;

// 0x05xx Notifications & Read-Sync
pub const OP_NOTIF_PUSH: u16 = 0x0501;
pub const OP_NOTIF_LIST_REQ: u16 = 0x0502;
pub const OP_NOTIF_LIST_RES: u16 = 0x0503;
pub const OP_READ_SYNC_SET: u16 = 0x0504;
pub const OP_PREFS_SET: u16 = 0x0505;

// 0x10xx Unicast UDP Datagrams
pub const OP_UDP_TYPING: u16 = 0x1003;
pub const OP_UDP_HEARTBEAT: u16 = 0x1004;
pub const OP_UDP_ACK: u16 = 0x1005;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Frame {
    pub version: u8,
    pub opcode: u16,
    pub flags: u8,
    pub request_id: u32,
    pub payload: Vec<u8>,
}

impl Frame {
    pub fn json<T: Serialize>(opcode: u16, flags: u8, request_id: u32, value: &T) -> Result<Self, String> {
        let payload = serde_json::to_vec(value).map_err(|e| e.to_string())?;
        if payload.len() > MAX_TCP_PAYLOAD {
            return Err(format!("payload exceeds {} bytes", MAX_TCP_PAYLOAD));
        }
        Ok(Self {
            version: PROTOCOL_VERSION,
            opcode,
            flags,
            request_id,
            payload,
        })
    }

    pub fn decode_json(&self) -> Result<Value, String> {
        if self.payload.is_empty() {
            return Ok(Value::Null);
        }
        serde_json::from_slice(&self.payload).map_err(|e| e.to_string())
    }
}

pub fn encode_frame(frame: &Frame) -> Result<Vec<u8>, String> {
    if frame.payload.len() > MAX_TCP_PAYLOAD {
        return Err(format!("payload exceeds {} bytes", MAX_TCP_PAYLOAD));
    }
    let ver = if frame.version == 0 { PROTOCOL_VERSION } else { frame.version };
    let mut buf = Vec::with_capacity(TCP_HEADER_SIZE + frame.payload.len());
    buf.extend_from_slice(&TCP_MAGIC);
    buf.push(ver);
    buf.extend_from_slice(&frame.opcode.to_be_bytes());
    buf.push(frame.flags);
    buf.extend_from_slice(&frame.request_id.to_be_bytes());
    buf.extend_from_slice(&(frame.payload.len() as u32).to_be_bytes());
    buf.extend_from_slice(&frame.payload);
    Ok(buf)
}

pub async fn write_frame<W: AsyncWrite + Unpin>(writer: &mut W, frame: &Frame) -> Result<(), String> {
    let raw = encode_frame(frame)?;
    writer.write_all(&raw).await.map_err(|e| e.to_string())?;
    writer.flush().await.map_err(|e| e.to_string())
}

pub async fn read_frame<R: AsyncRead + Unpin>(reader: &mut R) -> Result<Frame, String> {
    let mut hdr = [0u8; TCP_HEADER_SIZE];
    reader.read_exact(&mut hdr).await.map_err(|e| e.to_string())?;

    if hdr[0..4] != TCP_MAGIC {
        return Err("invalid HKC1 frame magic".to_string());
    }
    let version = hdr[4];
    if version != PROTOCOL_VERSION {
        return Err(format!("unsupported HKC1 version: {}", version));
    }

    let opcode = u16::from_be_bytes([hdr[5], hdr[6]]);
    let flags = hdr[7];
    let request_id = u32::from_be_bytes([hdr[8], hdr[9], hdr[10], hdr[11]]);
    let payload_len = u32::from_be_bytes([hdr[12], hdr[13], hdr[14], hdr[15]]) as usize;

    if payload_len > MAX_TCP_PAYLOAD {
        return Err(format!("payload too large: {}", payload_len));
    }

    let mut payload = vec![0u8; payload_len];
    if payload_len > 0 {
        reader.read_exact(&mut payload).await.map_err(|e| e.to_string())?;
    }

    Ok(Frame {
        version,
        opcode,
        flags,
        request_id,
        payload,
    })
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ChunkPayload {
    pub upload_id: [u8; 16],
    pub chunk_index: u32,
    pub data: Vec<u8>,
}

pub fn encode_chunk(chunk: &ChunkPayload) -> Result<Vec<u8>, String> {
    if chunk.data.len() > MAX_CHUNK_DATA {
        return Err(format!("chunk data exceeds {} bytes", MAX_CHUNK_DATA));
    }
    let mut buf = Vec::with_capacity(CHUNK_HEADER_SIZE + chunk.data.len());
    buf.extend_from_slice(&chunk.upload_id);
    buf.extend_from_slice(&chunk.chunk_index.to_be_bytes());
    buf.extend_from_slice(&chunk.data);
    Ok(buf)
}

pub fn decode_chunk(raw: &[u8]) -> Result<ChunkPayload, String> {
    if raw.len() < CHUNK_HEADER_SIZE {
        return Err("invalid binary chunk header".to_string());
    }
    let data_len = raw.len() - CHUNK_HEADER_SIZE;
    if data_len > MAX_CHUNK_DATA {
        return Err(format!("chunk data exceeds {} bytes", MAX_CHUNK_DATA));
    }
    let mut upload_id = [0u8; 16];
    upload_id.copy_from_slice(&raw[0..16]);
    let chunk_index = u32::from_be_bytes([raw[16], raw[17], raw[18], raw[19]]);
    Ok(ChunkPayload {
        upload_id,
        chunk_index,
        data: raw[20..].to_vec(),
    })
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Datagram {
    pub version: u8,
    pub opcode: u16,
    pub flags: u8,
    pub payload: Vec<u8>,
}

pub fn encode_datagram(dg: &Datagram) -> Result<Vec<u8>, String> {
    if dg.payload.len() > MAX_UDP_PAYLOAD {
        return Err(format!("UDP payload exceeds {} bytes", MAX_UDP_PAYLOAD));
    }
    let ver = if dg.version == 0 { PROTOCOL_VERSION } else { dg.version };
    let mut buf = Vec::with_capacity(UDP_HEADER_SIZE + dg.payload.len());
    buf.extend_from_slice(&UDP_MAGIC);
    buf.push(ver);
    buf.extend_from_slice(&dg.opcode.to_be_bytes());
    buf.push(dg.flags);
    buf.extend_from_slice(&(dg.payload.len() as u16).to_be_bytes());
    buf.extend_from_slice(&dg.payload);
    Ok(buf)
}

pub fn decode_datagram(raw: &[u8]) -> Result<Datagram, String> {
    if raw.len() < UDP_HEADER_SIZE {
        return Err("UDP datagram too short".to_string());
    }
    if raw.len() > MAX_UDP_DATAGRAM {
        return Err("UDP datagram too large".to_string());
    }
    if raw[0..4] != UDP_MAGIC {
        return Err("invalid HKU1 datagram magic".to_string());
    }
    let version = raw[4];
    if version != PROTOCOL_VERSION {
        return Err(format!("unsupported HKU1 version: {}", version));
    }
    let opcode = u16::from_be_bytes([raw[5], raw[6]]);
    let flags = raw[7];
    let payload_len = u16::from_be_bytes([raw[8], raw[9]]) as usize;
    if payload_len > MAX_UDP_PAYLOAD || payload_len != raw.len() - UDP_HEADER_SIZE {
        return Err("invalid HKU1 payload length".to_string());
    }
    Ok(Datagram {
        version,
        opcode,
        flags,
        payload: raw[UDP_HEADER_SIZE..].to_vec(),
    })
}

pub fn hex_encode(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for &b in bytes {
        out.push(HEX[(b >> 4) as usize] as char);
        out.push(HEX[(b & 0x0f) as usize] as char);
    }
    out
}

pub fn hex_decode(s: &str) -> Result<Vec<u8>, String> {
    let s = s.trim();
    if s.len() % 2 != 0 {
        return Err("odd hex string length".to_string());
    }
    let mut out = Vec::with_capacity(s.len() / 2);
    for i in (0..s.len()).step_by(2) {
        let byte = u8::from_str_radix(&s[i..i + 2], 16).map_err(|e| e.to_string())?;
        out.push(byte);
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::pin::Pin;
    use std::task::{Context, Poll};
    use tokio::io::ReadBuf;

    struct OneByteReader {
        data: Vec<u8>,
        pos: usize,
    }

    impl AsyncRead for OneByteReader {
        fn poll_read(
            mut self: Pin<&mut Self>,
            _cx: &mut Context<'_>,
            buf: &mut ReadBuf<'_>,
        ) -> Poll<std::io::Result<()>> {
            if self.pos >= self.data.len() {
                return Poll::Ready(Ok(()));
            }
            buf.put_slice(&[self.data[self.pos]]);
            self.pos += 1;
            Poll::Ready(Ok(()))
        }
    }

    #[test]
    fn frame_wire_bytes_match_go_big_endian() {
        let payload = br#"{"channel_id":7}"#.to_vec();
        let f = Frame {
            version: PROTOCOL_VERSION,
            opcode: OP_CHANNEL_MSG_SEND,
            flags: FLAG_NONE,
            request_id: 42,
            payload: payload.clone(),
        };
        let raw = encode_frame(&f).unwrap();
        let expected_hdr = [
            0x48, 0x4B, 0x43, 0x31, // "HKC1"
            0x01,       // Version 1
            0x01, 0x05, // Opcode 0x0105 BE
            0x00,                   // Flags
            0x00, 0x00, 0x00, 0x2A, // RequestID 42 BE
            0x00, 0x00, 0x00, payload.len() as u8,
        ];
        assert_eq!(&raw[..TCP_HEADER_SIZE], &expected_hdr);
        assert_eq!(&raw[TCP_HEADER_SIZE..], &payload[..]);
    }

    #[tokio::test]
    async fn read_frame_handles_sticky_and_one_byte_reads() {
        let f1 = Frame::json(OP_PING, FLAG_NONE, 1, &serde_json::json!({"a": "1"})).unwrap();
        let f2 = Frame::json(OP_PONG, FLAG_RESPONSE, 1, &serde_json::json!({"b": "2"})).unwrap();
        let mut stream = encode_frame(&f1).unwrap();
        stream.extend_from_slice(&encode_frame(&f2).unwrap());

        let mut reader = OneByteReader { data: stream, pos: 0 };
        let got1 = read_frame(&mut reader).await.unwrap();
        let got2 = read_frame(&mut reader).await.unwrap();
        assert_eq!(got1, f1);
        assert_eq!(got2, f2);
    }

    #[test]
    fn chunk_and_udp_datagram_round_trip() {
        let c = ChunkPayload {
            upload_id: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16],
            chunk_index: 7,
            data: vec![0x89, 0x50, 0x4E, 0x47],
        };
        let enc = encode_chunk(&c).unwrap();
        let dec = decode_chunk(&enc).unwrap();
        assert_eq!(dec, c);

        let dg = Datagram {
            version: PROTOCOL_VERSION,
            opcode: OP_UDP_TYPING,
            flags: FLAG_NONE,
            payload: br#"{"sid":"abc"}"#.to_vec(),
        };
        let raw_dg = encode_datagram(&dg).unwrap();
        assert_eq!(&raw_dg[0..4], b"HKU1");
        assert_eq!(decode_datagram(&raw_dg).unwrap(), dg);

        let oversized = Datagram {
            version: PROTOCOL_VERSION,
            opcode: OP_UDP_HEARTBEAT,
            flags: FLAG_NONE,
            payload: vec![b'x'; MAX_UDP_PAYLOAD + 1],
        };
        assert!(encode_datagram(&oversized).is_err());
    }
}
