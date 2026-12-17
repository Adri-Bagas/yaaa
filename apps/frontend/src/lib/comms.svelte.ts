import { invoke } from "@tauri-apps/api/core";
import { listen, type UnlistenFn } from "@tauri-apps/api/event";
import { isTauri } from "./runtime";

export const OP = {
  CHANNEL_LIST_REQ: 0x0101,
  CHANNEL_HISTORY_REQ: 0x0103,
  CHANNEL_MSG_SEND: 0x0105,
  CHANNEL_MSG_EVENT: 0x0106,
  CHANNEL_PIN_SET: 0x0107,
  CHANNEL_ACK_SEND: 0x0108,
  CHANNEL_MOD_ACTION: 0x0109,

  THREAD_LIST_REQ: 0x0201,
  INQUIRY_OPEN_REQ: 0x0203,
  THREAD_HISTORY_REQ: 0x0204,
  THREAD_MSG_SEND: 0x0206,
  THREAD_MSG_EVENT: 0x0207,
  THREAD_FLAG_CLARIFY: 0x0208,
  THREAD_CLOSE_NO_CHANGE: 0x0209,
  THREAD_STATE_EVENT: 0x020a,

  REPORT_CREATE: 0x0401,
  REPORT_LIST_REQ: 0x0402,
  REPORT_RESOLVE: 0x0404,
  REPORT_ALERT_EVENT: 0x0405,

  NOTIF_PUSH: 0x0501,
  NOTIF_LIST_REQ: 0x0502,
  READ_SYNC_SET: 0x0504,
  PREFS_SET: 0x0505,

  UDP_TYPING: 0x1003,
} as const;

export type CommsServerConfig = {
  tcpAddr: string;
  udpAddr: string | null;
};

export type ConnectionSnapshot = {
  connected: boolean;
  tcpAddr: string;
  udpAddr: string | null;
  userId: number | null;
  name: string | null;
  roles: string[];
  sessionId: string | null;
  sid: string | null;
};

export type Channel = {
  id: number;
  kind: "school_announcement" | "homeroom" | "subject" | string;
  academic_year_id: number;
  study_group_id: number | null;
  subject_id: number | null;
  title: string;
  is_locked: number;
  is_archived: number;
  created_at: string;
};

export type ChannelMessage = {
  id: number;
  channel_id: number;
  sender_user_id: number;
  sender_name?: string;
  reply_to_id: number | null;
  body: string;
  attachment_id: string | null;
  target_audience: string | null;
  is_pinned: number;
  is_today_banner: number;
  banner_date: string | null;
  is_hidden_by_mod: number;
  original_body: string | null;
  hidden_by_user_id: number | null;
  edited_at: string | null;
  created_at: string;
};

export type Thread = {
  id: number;
  kind: "leave_request" | "lesson_inquiry" | string;
  academic_year_id: number;
  student_user_id: number;
  study_group_id: number;
  ref_request_id: number | null;
  ref_schedule_id: number | null;
  lesson_date: string | null;
  reason_category: string | null;
  status: string;
  closed_by_user_id: number | null;
  locked_at: string | null;
  created_at: string;
};

export type ThreadMessage = {
  id: number;
  thread_id: number;
  sender_user_id: number;
  sender_name?: string;
  is_system_event: number;
  body: string;
  attachment_id: string | null;
  created_at: string;
};

export type Attachment = {
  id: string;
  uploader_user_id: number;
  scope_kind: string;
  scope_id: number;
  original_name: string;
  stored_name: string;
  mime_type: string;
  byte_size: number;
  sha256: string;
  is_quarantined: number;
  created_at: string;
};

export type SafetyReport = {
  id: number;
  target_kind: "channel_message" | "thread_message" | string;
  target_message_id: number;
  reporter_user_id: number;
  reported_user_id: number;
  category: string;
  note: string | null;
  snapshot_json: string;
  route_scope: "homeroom_staff" | "admin_only" | string;
  status: string;
  resolved_by_user_id: number | null;
  resolution_note: string | null;
  resolved_at: string | null;
  created_at: string;
};

export type NotificationItem = {
  id: number;
  user_id: number;
  tier: number;
  kind: string;
  ref_type: string;
  ref_id: number;
  title: string;
  safe_preview: string;
  is_read: number;
  read_at: string | null;
  created_at: string;
};

export type ReadCursor = {
  user_id: number;
  scope_type: "channel" | "thread" | string;
  scope_id: number;
  last_read_id: number;
  updated_at: string;
};

export type UserNotificationPref = {
  user_id: number;
  quiet_enabled: number;
  quiet_start: string;
  quiet_end: string;
  teaching_dnd: number;
  muted_channel_ids_json: string;
  updated_at: string;
};

export type DownloadAttachmentReply = {
  attachmentId: string;
  mimeType: string;
  byteSize: number;
  sha256: string;
  fileBase64: string;
};

export type SavedAttachmentReply = {
  attachmentId: string;
  filename: string;
  path: string;
  mimeType: string;
  byteSize: number;
};

export const INQUIRY_CATEGORY_LABEL: Record<string, string> = {
  gps_error: "GPS tidak terbaca / meleset di kelas",
  device_issue: "Kendala ponsel / aplikasi",
  missed_window: "Terlambat membuka jendela absen",
  school_dispensation: "Dispensasi / tugas sekolah",
  other: "Lainnya",
};

export const REPORT_CATEGORY_LABEL: Record<string, string> = {
  inappropriate_content: "Konten tidak pantas",
  bullying_harassment: "Perundungan / pelecehan",
  spam: "Spam / mengganggu",
  unsafe_behavior: "Perilaku tidak aman",
  other: "Lainnya",
};

export const THREAD_STATUS_LABEL: Record<string, string> = {
  open: "Terbuka",
  needs_clarification: "Perlu klarifikasi",
  resolved_approved: "Disetujui",
  resolved_rejected: "Ditolak",
  resolved_unchanged: "Ditutup tanpa ubah",
  resolved_corrected: "Diperbaiki",
};

export const CHANNEL_KIND_LABEL: Record<string, string> = {
  school_announcement: "Pengumuman Sekolah",
  homeroom: "Ruang Wali Kelas",
  subject: "Ruang Mapel",
};

export function isOutsideSchoolHoursWIB(date = new Date()): boolean {
  const wibMs = date.getTime() + 7 * 3600 * 1000;
  const wib = new Date(wibMs);
  const day = wib.getUTCDay(); // 0 = Sunday
  if (day === 0) return true;
  const mins = wib.getUTCHours() * 60 + wib.getUTCMinutes();
  return mins < 6 * 60 + 30 || mins > 16 * 60;
}

export function todayWIB(date = new Date()): string {
  const wib = new Date(date.getTime() + 7 * 3600 * 1000);
  return wib.toISOString().slice(0, 10);
}

export function formatCommsTime(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return "";
  return d.toLocaleTimeString("id-ID", { hour: "2-digit", minute: "2-digit" });
}

export function commsErrorMessage(raw: unknown): string {
  const msg = raw instanceof Error ? raw.message : String(raw ?? "");
  const code = msg.split(":")[0].trim();
  const map: Record<string, string> = {
    not_authenticated: "Sesi login belum siap untuk koneksi pesan.",
    comms_not_connected: "Koneksi pesan belum terhubung.",
    "comms not connected": "Koneksi pesan belum terhubung.",
    channel_locked: "Obrolan saluran sedang dikunci oleh guru.",
    student_muted: "Kamu sedang dibisukan sementara di saluran ini.",
    student_attachment_forbidden: "Siswa hanya dapat mengirim pesan teks di saluran kelas.",
    teacher_attachment_forbidden: "Hanya siswa yang dapat mengunggah bukti pada diskusi ini.",
    inquiry_window_expired: "Batas waktu sanggah maksimal 7 hari kalender dari tanggal pelajaran.",
    inquiry_already_exists: "Sanggah untuk jam pelajaran dan tanggal ini sudah ada.",
    already_reported: "Pesan ini sudah pernah kamu laporkan.",
    cannot_report_self: "Tidak dapat melaporkan pesan sendiri.",
    attachment_quarantined: "Lampiran sedang dikarantina oleh moderator.",
    file_too_large: "Ukuran berkas melebihi batas maksimal 5 MB.",
    invalid_attachment_type: "Format berkas harus JPG atau PNG.",
    invalid_mime: "Format berkas tidak didukung untuk ruang ini.",
    thread_locked: "Diskusi sudah ditutup dan tidak dapat dibalas lagi.",
    forbidden: "Kamu tidak memiliki izin untuk tindakan ini.",
  };
  return map[code] ?? (msg || "Terjadi kesalahan komunikasi");
}

function fileToBase64(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("Gagal membaca berkas"));
    reader.onload = () => {
      const res = String(reader.result ?? "");
      const idx = res.indexOf(",");
      resolve(idx >= 0 ? res.slice(idx + 1) : res);
    };
    reader.readAsDataURL(file);
  });
}

function base64ToBlob(b64: string, mimeType: string): Blob {
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return new Blob([bytes], { type: mimeType });
}

const DEFAULT_STATUS: ConnectionSnapshot = {
  connected: false,
  tcpAddr: "127.0.0.1:9000",
  udpAddr: "127.0.0.1:9001",
  userId: null,
  name: null,
  roles: [],
  sessionId: null,
  sid: null,
};

class CommsStore {
  available = isTauri;
  connecting = $state(false);
  status = $state<ConnectionSnapshot>({ ...DEFAULT_STATUS });
  error = $state("");

  channels = $state<Channel[]>([]);
  todayBanners = $state<ChannelMessage[]>([]);
  readCursors = $state<ReadCursor[]>([]);
  threads = $state<Thread[]>([]);
  notifications = $state<NotificationItem[]>([]);
  unreadCount = $state(0);
  prefs = $state<UserNotificationPref | null>(null);
  reports = $state<SafetyReport[]>([]);

  channelMessages = $state<Record<number, ChannelMessage[]>>({});
  threadMessages = $state<Record<number, ThreadMessage[]>>({});
  threadAttachments = $state<Record<number, Attachment[]>>({});
  threadCanWrite = $state<Record<number, boolean>>({});
  ackCounts = $state<Record<number, number>>({});
  ackedByMe = $state<Record<number, boolean>>({});
  senderNames = $state<Record<number, string>>({});
  typingByScope = $state<Record<string, { name: string; until: number }>>({});

  #initialized = false;
  #unlisteners: UnlistenFn[] = [];
  #typingTimers = new Map<string, ReturnType<typeof setTimeout>>();

  async init() {
    if (!isTauri || this.#initialized) return;
    this.#initialized = true;

    const uStatus = await listen<ConnectionSnapshot>("comms://status", (ev) => {
      this.status = ev.payload;
    });
    const uEvent = await listen<{ opcode: number; payload: Record<string, unknown> }>(
      "comms://event",
      (ev) => {
        this.#handleIncomingEvent(ev.payload.opcode, ev.payload.payload ?? {});
      },
    );
    this.#unlisteners.push(uStatus, uEvent);

    try {
      this.status = await invoke<ConnectionSnapshot>("comms_status");
    } catch {
      // ignore initial status probe errors
    }
  }

  #handleIncomingEvent(opcode: number, payload: Record<string, unknown>) {
    if (opcode === OP.CHANNEL_MSG_EVENT) {
      const eventType = payload.event as string | undefined;
      const channelId = Number(payload.channel_id ?? 0);
      if (eventType === "pin_updated" || eventType === "moderation") {
        void this.loadChannels();
        if (channelId > 0 && this.channelMessages[channelId]) {
          void this.loadChannelHistory(channelId);
        }
        return;
      }
      const msg = payload.message as ChannelMessage | undefined;
      const senderName = payload.sender_name as string | undefined;
      if (msg && msg.channel_id) {
        this.#clearTyping("channel", msg.channel_id);
        if (senderName) this.senderNames = { ...this.senderNames, [msg.sender_user_id]: senderName };
        const existing = this.channelMessages[msg.channel_id] ?? [];
        if (!existing.some((m) => m.id === msg.id)) {
          this.channelMessages = {
            ...this.channelMessages,
            [msg.channel_id]: [...existing, msg],
          };
        }
        if (msg.is_today_banner === 1) void this.loadChannels();
      }
      return;
    }

    if (opcode === OP.THREAD_MSG_EVENT) {
      const msg = payload.message as ThreadMessage | undefined;
      const senderName = payload.sender_name as string | undefined;
      if (msg && msg.thread_id) {
        this.#clearTyping("thread", msg.thread_id);
        if (senderName) this.senderNames = { ...this.senderNames, [msg.sender_user_id]: senderName };
        const existing = this.threadMessages[msg.thread_id] ?? [];
        if (!existing.some((m) => m.id === msg.id)) {
          this.threadMessages = {
            ...this.threadMessages,
            [msg.thread_id]: [...existing, msg],
          };
        }
      }
      return;
    }

    if (opcode === OP.THREAD_STATE_EVENT) {
      const threadId = Number(payload.thread_id ?? 0);
      const status = String(payload.status ?? "");
      const locked = Boolean(payload.locked);
      if (threadId > 0) {
        this.threads = this.threads.map((t) =>
          t.id === threadId
            ? { ...t, status: status || t.status, locked_at: locked ? new Date().toISOString() : t.locked_at }
            : t,
        );
        if (locked) {
          this.threadCanWrite = { ...this.threadCanWrite, [threadId]: false };
        }
        if (this.threadMessages[threadId]) {
          void this.loadThreadHistory(threadId);
        }
      }
      return;
    }

    if (opcode === OP.REPORT_ALERT_EVENT) {
      if (this.isModeratorOrStaff()) void this.loadReports();
      return;
    }

    if (opcode === OP.NOTIF_PUSH) {
      const notif = payload as unknown as NotificationItem;
      if (notif && notif.id) {
        if (!this.notifications.some((n) => n.id === notif.id)) {
          this.notifications = [notif, ...this.notifications];
          if (notif.is_read === 0) this.unreadCount += 1;
        }
      }
      return;
    }

    if (opcode === OP.READ_SYNC_SET) {
      const notifId = Number(payload.notif_id ?? 0);
      const markAll = Boolean(payload.mark_all_notifs);
      const now = new Date().toISOString();
      if (markAll) {
        this.notifications = this.notifications.map((n) => ({ ...n, is_read: 1, read_at: n.read_at ?? now }));
        this.unreadCount = 0;
      } else if (notifId > 0) {
        this.notifications = this.notifications.map((n) =>
          n.id === notifId ? { ...n, is_read: 1, read_at: n.read_at ?? now } : n,
        );
        this.unreadCount = this.notifications.filter((n) => n.is_read === 0).length;
      }
      const scopeType = payload.scope_type as string | undefined;
      const scopeId = Number(payload.scope_id ?? 0);
      const lastReadId = Number(payload.last_read_id ?? 0);
      if (scopeType && scopeId > 0 && lastReadId > 0) {
        const rest = this.readCursors.filter((c) => !(c.scope_type === scopeType && c.scope_id === scopeId));
        this.readCursors = [
          ...rest,
          { user_id: this.status.userId ?? 0, scope_type: scopeType, scope_id: scopeId, last_read_id: lastReadId, updated_at: now },
        ];
      }
      return;
    }

    if (opcode === OP.PREFS_SET && this.prefs) {
      this.prefs = {
        ...this.prefs,
        quiet_enabled: payload.quiet_enabled ? 1 : 0,
        quiet_start: String(payload.quiet_start ?? this.prefs.quiet_start),
        quiet_end: String(payload.quiet_end ?? this.prefs.quiet_end),
        teaching_dnd: payload.teaching_dnd ? 1 : 0,
      };
      return;
    }

    if (opcode === OP.UDP_TYPING) {
      const scope = String(
        payload.scope ?? (payload.channel_id ? "channel" : payload.thread_id ? "thread" : ""),
      );
      const scopeId = Number(payload.scope_id ?? payload.channel_id ?? payload.thread_id ?? 0);
      const typing = Boolean(payload.typing);
      const userId = Number(payload.user_id ?? 0);
      if (!scope || !scopeId || userId === this.status.userId) return;

      if (!typing) {
        this.#clearTyping(scope, scopeId);
        return;
      }

      const key = `${scope}:${scopeId}`;
      const existingTimer = this.#typingTimers.get(key);
      if (existingTimer) clearTimeout(existingTimer);

      const name = String(payload.name ?? this.senderNames[userId] ?? `Pengguna #${userId}`);
      this.typingByScope = { ...this.typingByScope, [key]: { name, until: Date.now() + 4000 } };
      this.#typingTimers.set(
        key,
        setTimeout(() => this.#clearTyping(scope, scopeId), 4000),
      );
    }
  }

  #clearTyping(scope: string, scopeId: number) {
    const key = `${scope}:${scopeId}`;
    const timer = this.#typingTimers.get(key);
    if (timer) {
      clearTimeout(timer);
      this.#typingTimers.delete(key);
    }
    if (key in this.typingByScope) {
      const next = { ...this.typingByScope };
      delete next[key];
      this.typingByScope = next;
    }
  }

  isModeratorOrStaff(): boolean {
    const roles = this.status.roles;
    return roles.some((r) => r === "teacher" || r === "homeroom" || r === "admin" || r === "staff");
  }

  async connect(): Promise<boolean> {
    if (!isTauri) return false;
    await this.init();
    if (this.connecting) return this.status.connected;
    this.connecting = true;
    this.error = "";
    try {
      await invoke("comms_connect", { token: null });
      this.status = await invoke<ConnectionSnapshot>("comms_status");
      await this.refreshAll();
      return true;
    } catch (e) {
      this.error = commsErrorMessage(e);
      return false;
    } finally {
      this.connecting = false;
    }
  }

  async disconnect() {
    if (!isTauri) return;
    try {
      await invoke("comms_disconnect");
    } catch {
      // ignore disconnect errors
    }
    this.reset();
  }

  reset() {
    this.status = { ...DEFAULT_STATUS, tcpAddr: this.status.tcpAddr, udpAddr: this.status.udpAddr };
    this.error = "";
    this.channels = [];
    this.todayBanners = [];
    this.readCursors = [];
    this.threads = [];
    this.notifications = [];
    this.unreadCount = 0;
    this.prefs = null;
    this.reports = [];
    this.channelMessages = {};
    this.threadMessages = {};
    this.threadAttachments = {};
    this.threadCanWrite = {};
    this.ackCounts = {};
    this.ackedByMe = {};
    this.typingByScope = {};
  }

  async request<T = Record<string, unknown>>(opcode: number, payload: Record<string, unknown> = {}): Promise<T> {
    if (!isTauri) throw new Error("comms_not_connected");
    return invoke<T>("comms_request", { opcode, payload });
  }

  async refreshAll() {
    if (!isTauri || !this.status.connected) return;
    await Promise.allSettled([
      this.loadChannels(),
      this.loadThreads(),
      this.loadNotifications(),
      this.isModeratorOrStaff() ? this.loadReports() : Promise.resolve([]),
    ]);
  }

  async loadChannels() {
    const res = await this.request<{
      channels: Channel[];
      today_banners: ChannelMessage[];
      read_cursors: ReadCursor[];
    }>(OP.CHANNEL_LIST_REQ, {});
    this.channels = res.channels ?? [];
    this.todayBanners = res.today_banners ?? [];
    this.readCursors = res.read_cursors ?? [];
    return this.channels;
  }

  async loadChannelHistory(channelId: number, beforeId = 0) {
    const res = await this.request<{ channel: Channel; messages: ChannelMessage[] }>(
      OP.CHANNEL_HISTORY_REQ,
      { channel_id: channelId, before_id: beforeId, limit: 50 },
    );
    // API returns newest-first (ORDER BY id DESC); reverse to chronological order for chat feed.
    const chrono = [...(res.messages ?? [])].reverse();
    if (beforeId > 0) {
      const existing = this.channelMessages[channelId] ?? [];
      const seen = new Set(existing.map((m) => m.id));
      const older = chrono.filter((m) => !seen.has(m.id));
      this.channelMessages = { ...this.channelMessages, [channelId]: [...older, ...existing] };
    } else {
      this.channelMessages = { ...this.channelMessages, [channelId]: chrono };
    }
    return res;
  }

  async sendChannelMessage(params: {
    channelId: number;
    body: string;
    replyToId?: number | null;
    attachmentId?: string | null;
    isPinned?: boolean;
    isTodayBanner?: boolean;
  }) {
    const res = await this.request<{ message: ChannelMessage }>(OP.CHANNEL_MSG_SEND, {
      channel_id: params.channelId,
      body: params.body,
      reply_to_id: params.replyToId ?? null,
      attachment_id: params.attachmentId ?? null,
      is_pinned: Boolean(params.isPinned),
      is_today_banner: Boolean(params.isTodayBanner),
    });
    if (res.message) {
      const existing = this.channelMessages[params.channelId] ?? [];
      if (!existing.some((m) => m.id === res.message.id)) {
        this.channelMessages = {
          ...this.channelMessages,
          [params.channelId]: [...existing, res.message],
        };
      }
      if (params.isTodayBanner || params.isPinned) void this.loadChannels();
    }
    return res.message;
  }

  async setChannelPin(channelId: number, messageId: number, isPinned: boolean, isTodayBanner: boolean) {
    await this.request(OP.CHANNEL_PIN_SET, {
      channel_id: channelId,
      message_id: messageId,
      is_pinned: isPinned,
      is_today_banner: isTodayBanner,
    });
    await Promise.all([this.loadChannels(), this.loadChannelHistory(channelId)]);
  }

  async ackChannelMessage(channelId: number, messageId: number) {
    const res = await this.request<{ message_id: number; ack_count: number }>(OP.CHANNEL_ACK_SEND, {
      channel_id: channelId,
      message_id: messageId,
    });
    this.ackCounts = { ...this.ackCounts, [messageId]: res.ack_count };
    this.ackedByMe = { ...this.ackedByMe, [messageId]: true };
    return res;
  }

  async moderateChannel(params: {
    channelId: number;
    action: "lock" | "unlock" | "mute_student" | "unmute_student" | "hide_message";
    studentUserId?: number;
    messageId?: number;
    durationHours?: number;
  }) {
    await this.request(OP.CHANNEL_MOD_ACTION, {
      channel_id: params.channelId,
      action: params.action,
      student_user_id: params.studentUserId ?? 0,
      message_id: params.messageId ?? 0,
      duration_hours: params.durationHours ?? 24,
    });
    await Promise.all([this.loadChannels(), this.loadChannelHistory(params.channelId)]);
  }

  async loadThreads() {
    const res = await this.request<{ threads: Thread[] }>(OP.THREAD_LIST_REQ, {});
    this.threads = res.threads ?? [];
    return this.threads;
  }

  async openLessonInquiry(params: {
    scheduleId: number;
    lessonDate: string;
    reasonCategory: string;
    note: string;
    attachmentId?: string | null;
  }) {
    const res = await this.request<{ thread: Thread; message: ThreadMessage }>(OP.INQUIRY_OPEN_REQ, {
      schedule_id: params.scheduleId,
      lesson_date: params.lessonDate,
      reason_category: params.reasonCategory,
      note: params.note,
      attachment_id: params.attachmentId ?? null,
    });
    if (res.thread) {
      this.threads = [res.thread, ...this.threads.filter((t) => t.id !== res.thread.id)];
      if (res.message) {
        this.threadMessages = { ...this.threadMessages, [res.thread.id]: [res.message] };
      }
      this.threadCanWrite = { ...this.threadCanWrite, [res.thread.id]: true };
    }
    return res.thread;
  }

  async loadThreadHistory(threadId: number) {
    const res = await this.request<{
      thread: Thread;
      can_write: boolean;
      messages: ThreadMessage[];
      attachments: Attachment[];
    }>(OP.THREAD_HISTORY_REQ, { thread_id: threadId });
    if (res.thread) {
      const idx = this.threads.findIndex((t) => t.id === res.thread.id);
      if (idx >= 0) {
        const next = [...this.threads];
        next[idx] = res.thread;
        this.threads = next;
      } else {
        this.threads = [res.thread, ...this.threads];
      }
    }
    this.threadMessages = { ...this.threadMessages, [threadId]: res.messages ?? [] };
    this.threadAttachments = { ...this.threadAttachments, [threadId]: res.attachments ?? [] };
    this.threadCanWrite = { ...this.threadCanWrite, [threadId]: Boolean(res.can_write) };
    return res;
  }

  async sendThreadMessage(threadId: number, body: string, attachmentId?: string | null) {
    const res = await this.request<{ message: ThreadMessage }>(OP.THREAD_MSG_SEND, {
      thread_id: threadId,
      body,
      attachment_id: attachmentId ?? null,
    });
    if (res.message) {
      const existing = this.threadMessages[threadId] ?? [];
      if (!existing.some((m) => m.id === res.message.id)) {
        this.threadMessages = { ...this.threadMessages, [threadId]: [...existing, res.message] };
      }
    }
    return res.message;
  }

  async flagThreadClarification(threadId: number, note: string) {
    await this.request(OP.THREAD_FLAG_CLARIFY, { thread_id: threadId, note });
    await this.loadThreadHistory(threadId);
  }

  async closeInquiryNoChange(threadId: number, reason: string) {
    await this.request(OP.THREAD_CLOSE_NO_CHANGE, { thread_id: threadId, reason });
    await this.loadThreadHistory(threadId);
  }

  async uploadFile(
    scopeKind: "leave_request" | "lesson_inquiry" | "channel",
    scopeId: number,
    file: File,
  ): Promise<Attachment> {
    if (!isTauri) throw new Error("comms_not_connected");
    if (file.size <= 0 || file.size > 5 * 1024 * 1024) {
      throw new Error("file_too_large");
    }
    const fileBase64 = await fileToBase64(file);
    const res = await invoke<{ attachment: Attachment }>("comms_upload_file", {
      scopeKind,
      scopeId,
      filename: file.name,
      mimeType: file.type || "application/octet-stream",
      fileBase64,
    });
    return res.attachment;
  }

  async downloadFileAsObjectUrl(attachmentId: string): Promise<{ url: string; mimeType: string }> {
    if (!isTauri) throw new Error("comms_not_connected");
    const reply = await invoke<DownloadAttachmentReply>("comms_download_file", { attachmentId });
    const blob = base64ToBlob(reply.fileBase64, reply.mimeType);
    return { url: URL.createObjectURL(blob), mimeType: reply.mimeType };
  }

  async saveAttachment(
    attachmentId: string,
    filename?: string,
    openAfter = false,
  ): Promise<SavedAttachmentReply> {
    if (!isTauri) throw new Error("comms_not_connected");
    return invoke<SavedAttachmentReply>("comms_save_file", {
      attachmentId,
      filename: filename ?? null,
      openAfter,
    });
  }

  async createReport(params: {
    targetKind: "channel_message" | "thread_message";
    targetMessageId: number;
    category: string;
    note: string;
  }) {
    return this.request<{ report: SafetyReport }>(OP.REPORT_CREATE, {
      target_kind: params.targetKind,
      target_message_id: params.targetMessageId,
      category: params.category,
      note: params.note,
    });
  }

  async loadReports() {
    const res = await this.request<{ reports: SafetyReport[] }>(OP.REPORT_LIST_REQ, {});
    this.reports = res.reports ?? [];
    return this.reports;
  }

  async resolveReport(params: {
    reportId: number;
    outcome: "action_taken" | "dismissed";
    resolutionNote: string;
    hideMessage?: boolean;
    quarantineAttachment?: boolean;
    muteStudentHours?: number;
  }) {
    await this.request(OP.REPORT_RESOLVE, {
      report_id: params.reportId,
      outcome: params.outcome,
      resolution_note: params.resolutionNote,
      hide_message: Boolean(params.hideMessage),
      quarantine_attachment: Boolean(params.quarantineAttachment),
      mute_student_hours: params.muteStudentHours ?? 0,
    });
    this.reports = this.reports.filter((r) => r.id !== params.reportId);
  }

  async loadNotifications() {
    const res = await this.request<{
      notifications: NotificationItem[];
      unread_count: number;
      read_cursors: ReadCursor[];
      prefs: UserNotificationPref;
    }>(OP.NOTIF_LIST_REQ, { limit: 60 });
    this.notifications = res.notifications ?? [];
    this.unreadCount = Number(res.unread_count ?? 0);
    this.readCursors = res.read_cursors ?? [];
    this.prefs = res.prefs ?? null;
    return res;
  }

  async markNotificationRead(notifId: number) {
    await this.request(OP.READ_SYNC_SET, { notif_id: notifId });
    const now = new Date().toISOString();
    this.notifications = this.notifications.map((n) =>
      n.id === notifId ? { ...n, is_read: 1, read_at: n.read_at ?? now } : n,
    );
    this.unreadCount = this.notifications.filter((n) => n.is_read === 0).length;
  }

  async markAllNotificationsRead() {
    await this.request(OP.READ_SYNC_SET, { mark_all_notifs: true });
    const now = new Date().toISOString();
    this.notifications = this.notifications.map((n) => ({ ...n, is_read: 1, read_at: n.read_at ?? now }));
    this.unreadCount = 0;
  }

  async syncReadCursor(scopeType: "channel" | "thread", scopeId: number, lastReadId: number) {
    if (!this.status.connected || lastReadId <= 0) return;
    await this.request(OP.READ_SYNC_SET, {
      scope_type: scopeType,
      scope_id: scopeId,
      last_read_id: lastReadId,
    });
  }

  async savePrefs(params: {
    quietEnabled: boolean;
    quietStart: string;
    quietEnd: string;
    teachingDnd: boolean;
    mutedChannelIds?: number[];
  }) {
    await this.request(OP.PREFS_SET, {
      quiet_enabled: params.quietEnabled,
      quiet_start: params.quietStart,
      quiet_end: params.quietEnd,
      teaching_dnd: params.teachingDnd,
      muted_channel_ids: params.mutedChannelIds ?? [],
    });
    await this.loadNotifications();
  }

  async sendTyping(scope: "channel" | "thread", scopeId: number, typing: boolean) {
    if (!isTauri || !this.status.connected) return;
    try {
      await invoke("comms_send_typing", { scope, scopeId, typing });
    } catch {
      // UDP typing is best-effort
    }
  }

  async getConfig(): Promise<CommsServerConfig> {
    if (!isTauri) return { tcpAddr: "127.0.0.1:9000", udpAddr: "127.0.0.1:9001" };
    return invoke<CommsServerConfig>("comms_get_config");
  }

  async setServerAddrs(tcpAddr: string, udpAddr: string | null): Promise<CommsServerConfig> {
    if (!isTauri) throw new Error("comms_not_connected");
    const cfg = await invoke<CommsServerConfig>("comms_set_server_addrs", {
      tcpAddr,
      udpAddr: udpAddr?.trim() ? udpAddr.trim() : null,
    });
    await this.disconnect();
    await this.connect();
    return cfg;
  }

  async ping(): Promise<{ ok?: boolean; server_time?: string }> {
    if (!isTauri) throw new Error("comms_not_connected");
    return invoke("comms_ping");
  }
}

export const comms = new CommsStore();
