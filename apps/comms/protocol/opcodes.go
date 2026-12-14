package protocol

var (
	// TCPMagic marks the start of every HKC1 length-prefixed TCP frame (0x484B4331).
	TCPMagic = [4]byte{'H', 'K', 'C', '1'}
	// UDPMagic marks the start of every HKU1 UDP datagram (0x484B5531).
	UDPMagic = [4]byte{'H', 'K', 'U', '1'}
)

const (
	ProtocolVersion uint8 = 0x01

	TCPHeaderSize   = 16
	MaxTCPPayload   = 65536 // 64 KiB
	UDPHeaderSize   = 10
	MaxUDPDatagram  = 1024
	MaxUDPPayload   = MaxUDPDatagram - UDPHeaderSize // 1014 bytes
	ChunkHeaderSize = 20                             // 16-byte UploadID + 4-byte ChunkIndex
	MaxChunkData    = 32768                          // 32 KiB
)

// Frame flags bitmask.
const (
	FlagNone     uint8 = 0x00
	FlagBinary   uint8 = 0x01
	FlagResponse uint8 = 0x02
	FlagError    uint8 = 0x04
)

// Opcodes for TCP (0x00xx - 0x05xx) and UDP (0x10xx).
const (
	// 0x00xx Session & Auth
	OpAuthHello uint16 = 0x0001
	OpAuthOK    uint16 = 0x0002
	OpAuthErr   uint16 = 0x0003
	OpPing      uint16 = 0x0004
	OpPong      uint16 = 0x0005
	OpLogout    uint16 = 0x0006
	OpError     uint16 = 0x00FF

	// 0x01xx Pillar 2: Class, Subject & School Channels
	OpChannelListReq    uint16 = 0x0101
	OpChannelListRes    uint16 = 0x0102
	OpChannelHistoryReq uint16 = 0x0103
	OpChannelHistoryRes uint16 = 0x0104
	OpChannelMsgSend    uint16 = 0x0105
	OpChannelMsgEvent   uint16 = 0x0106
	OpChannelPinSet     uint16 = 0x0107
	OpChannelAckSend    uint16 = 0x0108
	OpChannelModAction  uint16 = 0x0109

	// 0x02xx Pillar 1: Leave Request & Lesson Inquiry Threads
	OpThreadListReq       uint16 = 0x0201
	OpThreadListRes       uint16 = 0x0202
	OpInquiryOpenReq      uint16 = 0x0203
	OpThreadHistoryReq    uint16 = 0x0204
	OpThreadHistoryRes    uint16 = 0x0205
	OpThreadMsgSend       uint16 = 0x0206
	OpThreadMsgEvent      uint16 = 0x0207
	OpThreadFlagClarify   uint16 = 0x0208
	OpThreadCloseNoChange uint16 = 0x0209
	OpThreadStateEvent    uint16 = 0x020A

	// 0x03xx Chunked Binary File/Image Transfer
	OpFileUploadInit    uint16 = 0x0301
	OpFileUploadChunk   uint16 = 0x0302
	OpFileUploadDone    uint16 = 0x0303
	OpFileDownloadReq   uint16 = 0x0304
	OpFileDownloadChunk uint16 = 0x0305

	// 0x04xx Safety Reports
	OpReportCreate     uint16 = 0x0401
	OpReportListReq    uint16 = 0x0402
	OpReportListRes    uint16 = 0x0403
	OpReportResolve    uint16 = 0x0404
	OpReportAlertEvent uint16 = 0x0405

	// 0x05xx Notifications & Read-Sync
	OpNotifPush    uint16 = 0x0501
	OpNotifListReq uint16 = 0x0502
	OpNotifListRes uint16 = 0x0503
	OpReadSyncSet  uint16 = 0x0504
	OpPrefsSet     uint16 = 0x0505

	// 0x10xx Unicast UDP Datagrams
	OpUDPTyping    uint16 = 0x1003
	OpUDPHeartbeat uint16 = 0x1004
	OpUDPAck       uint16 = 0x1005
)
