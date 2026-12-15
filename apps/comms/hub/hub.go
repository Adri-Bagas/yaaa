package hub

import (
	"comms/protocol"
	"net"
	"sync"
	"sync/atomic"
	"time"
)

// Client represents a single authenticated TCP session (Desktop, Mobile, or CLI).
type Client struct {
	SessionID  string
	UserID     int64
	Name       string
	Roles      []string
	ClientType string
	UDPSID     string
	RemoteAddr string
	Send       chan protocol.Frame

	closeOnce sync.Once
	closed    atomic.Bool
	closeFn   func()
	lastSeen  atomic.Int64
	udpMu     sync.RWMutex
	udpAddr   net.Addr
}

// NewClient constructs a Client with a buffered outbound frame channel.
func NewClient(sessionID string, userID int64, roles []string, clientType, udpSID, remoteAddr string, closeFn func()) *Client {
	c := &Client{
		SessionID:  sessionID,
		UserID:     userID,
		Roles:      append([]string(nil), roles...),
		ClientType: clientType,
		UDPSID:     udpSID,
		RemoteAddr: remoteAddr,
		Send:       make(chan protocol.Frame, 64),
		closeFn:    closeFn,
	}
	c.Touch()
	return c
}

// Touch updates the client's last-seen timestamp.
func (c *Client) Touch() {
	c.lastSeen.Store(time.Now().UnixNano())
}

// LastSeen returns the last activity timestamp.
func (c *Client) LastSeen() time.Time {
	return time.Unix(0, c.lastSeen.Load())
}

// SetUDPAddr records the latest observed unicast UDP source address for this session.
func (c *Client) SetUDPAddr(addr net.Addr) {
	c.udpMu.Lock()
	c.udpAddr = addr
	c.udpMu.Unlock()
}

// UDPAddr returns the latest observed unicast UDP address, if any.
func (c *Client) UDPAddr() net.Addr {
	c.udpMu.RLock()
	defer c.udpMu.RUnlock()
	return c.udpAddr
}

// TrySend queues a frame without blocking the Hub lock; returns false if dropped or closed.
func (c *Client) TrySend(f protocol.Frame) bool {
	if c.closed.Load() {
		return false
	}
	select {
	case c.Send <- f:
		return true
	default:
		return false
	}
}

// Close marks the client closed and closes its underlying network connection.
func (c *Client) Close() {
	c.closeOnce.Do(func() {
		c.closed.Store(true)
		if c.closeFn != nil {
			c.closeFn()
		}
	})
}

// Hub manages all active TCP sessions, multi-device user mappings, UDP SIDs, and channel subscriptions.
type Hub struct {
	mu        sync.RWMutex
	bySession map[string]*Client
	byUser    map[int64]map[string]*Client
	byUDPSID  map[string]*Client
	channels  map[int64]map[string]*Client
}

// New creates an empty Hub.
func New() *Hub {
	return &Hub{
		bySession: make(map[string]*Client),
		byUser:    make(map[int64]map[string]*Client),
		byUDPSID:  make(map[string]*Client),
		channels:  make(map[int64]map[string]*Client),
	}
}

// Register adds an authenticated client session to the Hub.
func (h *Hub) Register(c *Client) {
	h.mu.Lock()
	defer h.mu.Unlock()

	h.bySession[c.SessionID] = c
	if h.byUser[c.UserID] == nil {
		h.byUser[c.UserID] = make(map[string]*Client)
	}
	h.byUser[c.UserID][c.SessionID] = c
	if c.UDPSID != "" {
		h.byUDPSID[c.UDPSID] = c
	}
}

// Unregister removes a session from all Hub indexes and channel rooms.
func (h *Hub) Unregister(sessionID string) {
	h.mu.Lock()
	c, ok := h.bySession[sessionID]
	if !ok {
		h.mu.Unlock()
		return
	}
	delete(h.bySession, sessionID)

	if userMap := h.byUser[c.UserID]; userMap != nil {
		delete(userMap, sessionID)
		if len(userMap) == 0 {
			delete(h.byUser, c.UserID)
		}
	}
	if c.UDPSID != "" {
		delete(h.byUDPSID, c.UDPSID)
	}
	for chanID, members := range h.channels {
		delete(members, sessionID)
		if len(members) == 0 {
			delete(h.channels, chanID)
		}
	}
	h.mu.Unlock()
}

// JoinChannel subscribes an active session to channel fan-out events.
func (h *Hub) JoinChannel(sessionID string, channelID int64) bool {
	h.mu.Lock()
	defer h.mu.Unlock()

	c, ok := h.bySession[sessionID]
	if !ok {
		return false
	}
	if h.channels[channelID] == nil {
		h.channels[channelID] = make(map[string]*Client)
	}
	h.channels[channelID][sessionID] = c
	return true
}

// LeaveChannel unsubscribes a session from channel fan-out events.
func (h *Hub) LeaveChannel(sessionID string, channelID int64) {
	h.mu.Lock()
	defer h.mu.Unlock()

	if members := h.channels[channelID]; members != nil {
		delete(members, sessionID)
		if len(members) == 0 {
			delete(h.channels, channelID)
		}
	}
}

// IsInChannel reports whether sessionID is subscribed to channelID.
func (h *Hub) IsInChannel(sessionID string, channelID int64) bool {
	h.mu.RLock()
	defer h.mu.RUnlock()

	members := h.channels[channelID]
	return members != nil && members[sessionID] != nil
}

// LookupByUDPSID finds the active session matching a UDP session token.
func (h *Hub) LookupByUDPSID(sid string) (*Client, bool) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	c, ok := h.byUDPSID[sid]
	return c, ok
}

// TouchHeartbeat validates a UDP SID and updates its last-seen timestamp.
func (h *Hub) TouchHeartbeat(sid string) (*Client, bool) {
	c, ok := h.LookupByUDPSID(sid)
	if !ok {
		return nil, false
	}
	c.Touch()
	return c, true
}

// SendToUser delivers a frame to all active devices of userID.
func (h *Hub) SendToUser(userID int64, f protocol.Frame) int {
	h.mu.RLock()
	userMap := h.byUser[userID]
	targets := make([]*Client, 0, len(userMap))
	for _, c := range userMap {
		targets = append(targets, c)
	}
	h.mu.RUnlock()

	sent := 0
	for _, c := range targets {
		if c.TrySend(f) {
			sent++
		}
	}
	return sent
}

// BroadcastChannel delivers a frame to all subscribed sessions in channelID except excludeSessionID.
func (h *Hub) BroadcastChannel(channelID int64, f protocol.Frame, excludeSessionID string) int {
	h.mu.RLock()
	members := h.channels[channelID]
	targets := make([]*Client, 0, len(members))
	for sid, c := range members {
		if sid == excludeSessionID {
			continue
		}
		targets = append(targets, c)
	}
	h.mu.RUnlock()

	sent := 0
	for _, c := range targets {
		if c.TrySend(f) {
			sent++
		}
	}
	return sent
}

// DisconnectUser forcibly closes all active sessions for userID (e.g. on device reset or deactivation).
func (h *Hub) DisconnectUser(userID int64) int {
	h.mu.RLock()
	userMap := h.byUser[userID]
	targets := make([]*Client, 0, len(userMap))
	for _, c := range userMap {
		targets = append(targets, c)
	}
	h.mu.RUnlock()

	for _, c := range targets {
		h.Unregister(c.SessionID)
		c.Close()
	}
	return len(targets)
}

// Stats returns the current count of active sessions and unique online users.
func (h *Hub) Stats() (sessions int, users int) {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return len(h.bySession), len(h.byUser)
}
