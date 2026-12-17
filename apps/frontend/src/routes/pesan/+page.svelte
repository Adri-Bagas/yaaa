<script lang="ts">
  import { page } from "$app/state";
  import { goto } from "$app/navigation";
  import { onMount } from "svelte";
  import { requireLogin } from "$lib/auth";
  import { session } from "$lib/api";
  import { teacherNav } from "$lib/teacher/nav";
  import BottomNav from "$lib/BottomNav.svelte";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, destructive, empty, field, primary, secondary } from "$lib/ui/form";
  import {
    CHANNEL_KIND_LABEL,
    comms,
    commsErrorMessage,
    formatCommsTime,
    INQUIRY_CATEGORY_LABEL,
    isOutsideSchoolHoursWIB,
    REPORT_CATEGORY_LABEL,
    THREAD_STATUS_LABEL,
    type Channel,
    type ChannelMessage,
    type NotificationItem,
    type SafetyReport,
  } from "$lib/comms.svelte";
  import ReportModal from "$lib/comms/ReportModal.svelte";
  import ThreadPanel from "$lib/comms/ThreadPanel.svelte";

  type Tab = "ruang" | "diskusi" | "notifikasi" | "laporan";

  let tab = $state<Tab>("ruang");
  let selectedChannelId = $state<number | null>(null);
  let selectedThreadId = $state<number | null>(null);
  let mobileShowDetail = $state(false);

  let channelBody = $state("");
  let replyTo = $state<ChannelMessage | null>(null);
  let pendingFile = $state<File | null>(null);
  let sendPin = $state(false);
  let sendBanner = $state(false);
  let sendingChannel = $state(false);
  let channelError = $state("");
  let loadingChannel = $state(false);

  let reportOpen = $state(false);
  let reportMsgId = $state(0);
  let reportPreview = $state("");

  let activeReportId = $state<number | null>(null);
  let resolveOutcome = $state<"action_taken" | "dismissed">("action_taken");
  let resolveNote = $state("");
  let resolveHide = $state(true);
  let resolveQuarantine = $state(false);
  let resolveMute = $state(false);
  let resolving = $state(false);
  let resolveError = $state("");

  let previews = $state<Record<string, { url: string; mimeType: string }>>({});
  let previewLoading = $state<Record<string, boolean>>({});
  let savedPaths = $state<Record<string, string>>({});
  let savingAttachment = $state<Record<string, boolean>>({});
  let lastTypingSentAt = 0;

  const roles = $derived(session.user?.roles ?? []);
  const isStaffOrTeacher = $derived(
    roles.some((r) => r === "teacher" || r === "homeroom" || r === "admin" || r === "staff"),
  );
  const isAdminOnly = $derived(
    roles.some((r) => r === "admin" || r === "staff") &&
      !roles.some((r) => r === "teacher" || r === "homeroom"),
  );
  const myUserId = $derived(comms.status.userId ?? session.user?.id ?? 0);
  const outsideHours = $derived(isOutsideSchoolHoursWIB());

  const tabOptions = $derived<{ value: Tab; label: string }[]>([
    { value: "ruang", label: "Ruang Kelas" },
    { value: "diskusi", label: "Diskusi" },
    {
      value: "notifikasi",
      label: comms.unreadCount > 0 ? `Notifikasi (${comms.unreadCount})` : "Notifikasi",
    },
    ...(isStaffOrTeacher
      ? [
          {
            value: "laporan" as const,
            label: comms.reports.length > 0 ? `Laporan (${comms.reports.length})` : "Laporan",
          },
        ]
      : []),
  ]);

  const activeChannel = $derived(comms.channels.find((c) => c.id === selectedChannelId) ?? null);
  const channelMsgs = $derived(selectedChannelId ? (comms.channelMessages[selectedChannelId] ?? []) : []);
  const pinnedMsgs = $derived(
    channelMsgs.filter((m) => (m.is_pinned === 1 || m.is_today_banner === 1) && m.is_hidden_by_mod === 0),
  );
  const typingInfo = $derived(selectedChannelId ? comms.typingByScope[`channel:${selectedChannelId}`] : undefined);

  function canModerate(ch: Channel | null): boolean {
    if (!ch) return false;
    if (roles.some((r) => r === "admin" || r === "staff")) return true;
    if (ch.kind === "school_announcement") return false;
    return roles.some((r) => r === "teacher" || r === "homeroom");
  }

  function canPost(ch: Channel | null): boolean {
    if (!ch || ch.is_archived === 1) return false;
    if (ch.kind === "school_announcement") {
      return roles.some((r) => r === "admin" || r === "staff");
    }
    if (ch.is_locked === 1 && !canModerate(ch)) return false;
    return true;
  }

  onMount(async () => {
    if (!requireLogin()) return;
    const qTab = page.url.searchParams.get("tab") as Tab | null;
    if (qTab && ["ruang", "diskusi", "notifikasi", "laporan"].includes(qTab)) {
      tab = qTab;
    }
    const qCh = Number(page.url.searchParams.get("channel") ?? 0);
    const qTh = Number(page.url.searchParams.get("thread") ?? 0);
    if (qCh > 0) {
      selectedChannelId = qCh;
      mobileShowDetail = true;
    }
    if (qTh > 0) {
      selectedThreadId = qTh;
      mobileShowDetail = true;
    }

    if (comms.available) {
      if (!comms.status.connected) {
        await comms.connect();
      } else {
        await comms.refreshAll();
      }
      if (!selectedChannelId && comms.channels.length > 0) {
        selectedChannelId = comms.channels[0].id;
      }
      if (!selectedThreadId && comms.threads.length > 0) {
        selectedThreadId = comms.threads[0].id;
      }
    }
  });

  $effect(() => {
    const chId = selectedChannelId;
    if (tab !== "ruang" || !chId || !comms.status.connected) return;
    loadingChannel = true;
    channelError = "";
    comms
      .loadChannelHistory(chId)
      .then((res) => {
        const last = res.messages?.at(0);
        if (last) void comms.syncReadCursor("channel", chId, last.id);
      })
      .catch((e) => (channelError = commsErrorMessage(e)))
      .finally(() => (loadingChannel = false));
  });

  function selectChannel(id: number) {
    selectedChannelId = id;
    replyTo = null;
    pendingFile = null;
    channelError = "";
    mobileShowDetail = true;
  }

  function selectThread(id: number) {
    selectedThreadId = id;
    mobileShowDetail = true;
  }

  function onChannelFileChange(e: Event) {
    const input = e.currentTarget as HTMLInputElement;
    const picked = input.files?.[0] ?? null;
    if (!picked) {
      pendingFile = null;
      return;
    }
    if (!["application/pdf", "image/jpeg", "image/png"].includes(picked.type)) {
      channelError = "Lampiran mendukung PDF, JPG, atau PNG.";
      input.value = "";
      pendingFile = null;
      return;
    }
    if (picked.size > 5 * 1024 * 1024) {
      channelError = "Ukuran lampiran maksimal 5 MB.";
      input.value = "";
      pendingFile = null;
      return;
    }
    channelError = "";
    pendingFile = picked;
  }

  async function submitChannelMsg(e?: Event) {
    e?.preventDefault();
    if (!selectedChannelId || sendingChannel || !canPost(activeChannel)) return;
    const text = channelBody.trim();
    if (!text && !pendingFile) return;

    sendingChannel = true;
    channelError = "";
    try {
      let attachmentId: string | null = null;
      if (pendingFile) {
        const att = await comms.uploadFile("channel", selectedChannelId, pendingFile);
        attachmentId = att.id;
      }
      await comms.sendChannelMessage({
        channelId: selectedChannelId,
        body: text,
        replyToId: replyTo?.id ?? null,
        attachmentId,
        isPinned: canModerate(activeChannel) ? sendPin : false,
        isTodayBanner: canModerate(activeChannel) ? sendBanner : false,
      });
      channelBody = "";
      replyTo = null;
      pendingFile = null;
      sendPin = false;
      sendBanner = false;
      void comms.sendTyping("channel", selectedChannelId, false);
    } catch (err) {
      channelError = commsErrorMessage(err);
    } finally {
      sendingChannel = false;
    }
  }

  function onComposerKeydown(e: KeyboardEvent) {
    if (e.key === "Enter" && !e.shiftKey && !e.isComposing) {
      e.preventDefault();
      void submitChannelMsg();
    }
  }

  function onComposerInput() {
    if (!selectedChannelId) return;
    const now = Date.now();
    if (now - lastTypingSentAt > 2000) {
      lastTypingSentAt = now;
      void comms.sendTyping("channel", selectedChannelId, true);
    }
  }

  async function openAttachment(attId: string) {
    if (previews[attId] || previewLoading[attId]) return;
    previewLoading = { ...previewLoading, [attId]: true };
    channelError = "";
    try {
      const res = await comms.downloadFileAsObjectUrl(attId);
      previews = { ...previews, [attId]: res };
    } catch (e) {
      channelError = commsErrorMessage(e);
    } finally {
      previewLoading = { ...previewLoading, [attId]: false };
    }
  }

  async function downloadAttachment(attId: string, openAfter = false) {
    if (savingAttachment[attId]) return;
    savingAttachment = { ...savingAttachment, [attId]: true };
    channelError = "";
    try {
      const saved = await comms.saveAttachment(attId, undefined, openAfter);
      savedPaths = { ...savedPaths, [attId]: saved.path };
    } catch (e) {
      channelError = commsErrorMessage(e);
    } finally {
      savingAttachment = { ...savingAttachment, [attId]: false };
    }
  }

  async function toggleLock() {
    if (!activeChannel) return;
    try {
      await comms.moderateChannel({
        channelId: activeChannel.id,
        action: activeChannel.is_locked === 1 ? "unlock" : "lock",
      });
    } catch (e) {
      channelError = commsErrorMessage(e);
    }
  }

  async function hideMessage(msg: ChannelMessage) {
    if (!activeChannel) return;
    try {
      await comms.moderateChannel({
        channelId: activeChannel.id,
        action: "hide_message",
        messageId: msg.id,
      });
    } catch (e) {
      channelError = commsErrorMessage(e);
    }
  }

  async function muteStudent(msg: ChannelMessage) {
    if (!activeChannel) return;
    try {
      await comms.moderateChannel({
        channelId: activeChannel.id,
        action: "mute_student",
        studentUserId: msg.sender_user_id,
        durationHours: 24,
      });
    } catch (e) {
      channelError = commsErrorMessage(e);
    }
  }

  async function togglePin(msg: ChannelMessage, todayBanner: boolean) {
    if (!activeChannel) return;
    try {
      const nextPin = todayBanner ? true : msg.is_pinned !== 1;
      const nextBanner = todayBanner ? msg.is_today_banner !== 1 : false;
      await comms.setChannelPin(activeChannel.id, msg.id, nextPin, nextBanner);
    } catch (e) {
      channelError = commsErrorMessage(e);
    }
  }

  async function openNotif(n: NotificationItem) {
    if (n.is_read === 0) {
      void comms.markNotificationRead(n.id);
    }
    if (n.ref_type === "channel") {
      tab = "ruang";
      selectChannel(n.ref_id);
    } else if (n.ref_type === "thread") {
      tab = "diskusi";
      selectThread(n.ref_id);
    } else if (n.ref_type === "safety_report" && isStaffOrTeacher) {
      tab = "laporan";
      activeReportId = n.ref_id;
    }
  }

  async function toggleTeachingDnd() {
    const p = comms.prefs;
    try {
      await comms.savePrefs({
        quietEnabled: Boolean(p?.quiet_enabled),
        quietStart: p?.quiet_start ?? "16:00",
        quietEnd: p?.quiet_end ?? "06:30",
        teachingDnd: !(p?.teaching_dnd === 1),
      });
    } catch (e) {
      channelError = commsErrorMessage(e);
    }
  }

  function parseSnapshot(rep: SafetyReport): { body?: string; attachment_id?: string } {
    try {
      return JSON.parse(rep.snapshot_json) as { body?: string; attachment_id?: string };
    } catch {
      return {};
    }
  }

  async function submitResolve(e: SubmitEvent, repId: number) {
    e.preventDefault();
    if (resolving || !resolveNote.trim()) return;
    resolving = true;
    resolveError = "";
    try {
      await comms.resolveReport({
        reportId: repId,
        outcome: resolveOutcome,
        resolutionNote: resolveNote.trim(),
        hideMessage: resolveOutcome === "action_taken" && resolveHide,
        quarantineAttachment: resolveOutcome === "action_taken" && resolveQuarantine,
        muteStudentHours: resolveOutcome === "action_taken" && resolveMute ? 24 : 0,
      });
      activeReportId = null;
      resolveNote = "";
    } catch (err) {
      resolveError = commsErrorMessage(err);
    } finally {
      resolving = false;
    }
  }
</script>

{#if isStaffOrTeacher}
  <AppHeader
    title="Pesan & Saluran"
    sub="Pengumuman sekolah, ruang kelas, dan diskusi kehadiran"
    nav={isAdminOnly ? [] : teacherNav()}
  >
    {#snippet aside()}
      <div class="flex items-center gap-2">
        {#if isAdminOnly}
          <a
            href="/admin"
            class="inline-flex h-10 items-center rounded-[var(--radius-control)] border border-white/25 px-3 text-xs font-semibold text-band-ink hover:bg-white/10"
          >
            Panel Admin
          </a>
        {/if}
        <span
          class="rounded-[var(--radius-chip)] px-2.5 py-1 text-[11px] font-semibold {comms.status.connected
            ? 'bg-present-soft text-present-ink'
            : 'bg-white/15 text-band-ink'}"
        >
          {comms.status.connected ? "Terhubung" : "Offline"}
        </span>
      </div>
    {/snippet}
  </AppHeader>
{:else}
  <header class="bg-band px-5 pt-[calc(var(--safe-top)+18px)] pb-5 text-band-ink">
    <div class="mx-auto flex max-w-[430px] items-center justify-between gap-3">
      <div class="min-w-0">
        <h1 class="text-[22px] font-bold">Pesan & Ruang</h1>
        <p class="text-sm text-band-ink-2">Info kelas, sanggah & diskusi izin</p>
      </div>
      <span
        class="shrink-0 rounded-[var(--radius-chip)] px-2.5 py-1 text-[11px] font-semibold {comms.status.connected
          ? 'bg-present-soft text-present-ink'
          : 'bg-white/15 text-band-ink'}"
      >
        {comms.status.connected ? "Terhubung" : "Offline"}
      </span>
    </div>
  </header>
{/if}

<main
  class="mx-auto flex w-full flex-col gap-4 px-5 pt-4 pb-28 {isStaffOrTeacher
    ? 'max-w-[430px] lg:max-w-[1280px] lg:px-8 lg:pb-10'
    : 'max-w-[430px]'}"
>
  {#if !comms.available}
    <section class={empty}>
      <p class="font-semibold text-ink">Fitur pesan berjalan di aplikasi HadirKu Desktop & Mobile</p>
      <p class="mt-1 text-sm text-ink-2">
        Koneksi socket TCP/UDP langsung menuju server sekolah tersedia saat aplikasi dijalankan melalui Tauri.
      </p>
    </section>
  {:else}
    {#if !comms.status.connected}
      <div class="flex flex-wrap items-center justify-between gap-3 rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
        <div class="min-w-0">
          <p class="text-sm font-semibold text-ink">
            {comms.connecting ? "Menghubungkan ke server pesan…" : "Belum terhubung ke server pesan"}
          </p>
          <p class="text-xs text-ink-2">
            {comms.error || `Tujuan TCP: ${comms.status.tcpAddr}`}
          </p>
        </div>
        <div class="flex items-center gap-2">
          <button type="button" onclick={() => goto("/profil/pengaturan")} class="{secondary} !h-10 px-3 text-xs">
            Atur Server
          </button>
          <button
            type="button"
            disabled={comms.connecting}
            onclick={() => comms.connect()}
            class="{primary} !h-10 px-3 text-xs"
          >
            {comms.connecting ? "Menghubungkan…" : "Hubungkan"}
          </button>
        </div>
      </div>
    {/if}

    <Segmented label="Bagian pesan" options={tabOptions} bind:value={tab} />

    <!-- TAB 1: RUANG KELAS (Pillar 2) -->
    {#if tab === "ruang"}
      <div class="grid gap-4 {isStaffOrTeacher ? 'lg:grid-cols-[320px_1fr]' : ''}">
        <section
          aria-label="Daftar saluran"
          class="space-y-2 {mobileShowDetail && selectedChannelId ? (isStaffOrTeacher ? 'hidden lg:block' : 'hidden') : 'block'}"
        >
          {#if comms.channels.length === 0}
            <p class={empty}>Belum ada saluran untuk tahun ajaran aktif.</p>
          {:else}
            <ul class="divide-y divide-rule overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
              {#each comms.channels as ch (ch.id)}
                {@const active = selectedChannelId === ch.id}
                <li>
                  <button
                    type="button"
                    onclick={() => selectChannel(ch.id)}
                    class="flex min-h-14 w-full items-center justify-between gap-3 px-4 py-3 text-left transition-colors {active
                      ? 'bg-action-soft/45'
                      : 'hover:bg-sunken'}"
                  >
                    <div class="min-w-0">
                      <p class="truncate text-sm font-bold text-ink">{ch.title}</p>
                      <p class="text-xs text-ink-2">{CHANNEL_KIND_LABEL[ch.kind] ?? ch.kind}</p>
                    </div>
                    {#if ch.is_locked === 1}
                      <Icon name="lock" size={15} class="shrink-0 text-ink-3" />
                    {:else}
                      <Icon name="next" size={16} class="shrink-0 text-ink-3" />
                    {/if}
                  </button>
                </li>
              {/each}
            </ul>
          {/if}
        </section>

        <section
          aria-label="Isi saluran"
          class="flex min-h-[460px] flex-col rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] {!mobileShowDetail || !selectedChannelId ? (isStaffOrTeacher ? 'hidden lg:flex' : 'hidden') : 'flex'}"
        >
          {#if !activeChannel}
            <div class="m-auto p-6 text-center text-sm text-ink-2">Pilih saluran untuk melihat pesan.</div>
          {:else}
            <header class="flex items-center justify-between gap-2 border-b border-rule px-4 py-3">
              <div class="flex min-w-0 items-center gap-2">
                <button
                  type="button"
                  onclick={() => (mobileShowDetail = false)}
                  aria-label="Kembali ke daftar saluran"
                  class="flex size-10 items-center justify-center rounded-[var(--radius-control)] hover:bg-sunken {isStaffOrTeacher ? 'lg:hidden' : ''}"
                >
                  <Icon name="back" size={18} />
                </button>
                <div class="min-w-0">
                  <h2 class="truncate text-base font-bold text-ink">{activeChannel.title}</h2>
                  <p class="text-xs text-ink-2">
                    {CHANNEL_KIND_LABEL[activeChannel.kind] ?? activeChannel.kind}
                    {#if activeChannel.is_locked === 1}· Obrolan dikunci{/if}
                  </p>
                </div>
              </div>
              {#if canModerate(activeChannel)}
                <button type="button" onclick={toggleLock} class="{secondary} !h-10 px-3 text-xs">
                  {activeChannel.is_locked === 1 ? "Buka obrolan" : "Kunci obrolan"}
                </button>
              {/if}
            </header>

            {#if pinnedMsgs.length > 0}
              <div class="border-b border-rule bg-sunken/70 px-4 py-2.5 text-xs">
                <p class="flex items-center gap-1.5 font-bold text-action">
                  <Icon name="pin" size={13} />
                  <span>Disematkan ({pinnedMsgs.length})</span>
                </p>
                <p class="mt-0.5 line-clamp-2 text-ink">{pinnedMsgs[0].body}</p>
              </div>
            {/if}

            {#if outsideHours}
              <p class="border-b border-rule bg-ground px-4 py-2 text-xs text-ink-2">
                Di luar jam sekolah (06.30–16.00 WIB). Pesan tetap terkirim; guru membalas saat sempat.
              </p>
            {/if}

            <div class="flex-1 space-y-3 overflow-y-auto p-4">
              {#if channelError}
                <p role="alert" class={alert}>{channelError}</p>
              {/if}

              {#if loadingChannel && channelMsgs.length === 0}
                <p class="text-sm text-ink-2">Memuat pesan…</p>
              {:else if channelMsgs.length === 0}
                <p class="py-8 text-center text-sm text-ink-2">Belum ada pesan di saluran ini.</p>
              {:else}
                <ol class="space-y-3">
                  {#each channelMsgs as m (m.id)}
                    {@const mine = m.sender_user_id === myUserId}
                    {@const ackCount = comms.ackCounts[m.id]}
                    {@const acked = comms.ackedByMe[m.id]}
                    {@const preview = m.attachment_id ? previews[m.attachment_id] : undefined}
                    {@const parentMsg = m.reply_to_id ? channelMsgs.find((x) => x.id === m.reply_to_id) : undefined}
                    <li
                      class="rounded-[var(--radius-card)] border p-3.5 text-sm {mine
                        ? 'border-action/30 bg-action-soft/25'
                        : 'border-rule bg-ground'}"
                    >
                      <div class="flex flex-wrap items-center justify-between gap-2 text-xs">
                        <div class="flex items-center gap-2">
                          <span class="font-bold text-ink">
                            {mine ? "Anda" : m.sender_name ?? comms.senderNames[m.sender_user_id] ?? `Pengguna #${m.sender_user_id}`}
                          </span>
                          {#if m.is_today_banner === 1}
                            <span class="rounded-[var(--radius-chip)] bg-present-soft px-2 py-0.5 text-[10px] font-semibold text-present-ink">
                              Info Hari Ini
                            </span>
                          {:else if m.is_pinned === 1}
                            <span class="rounded-[var(--radius-chip)] bg-action-soft px-2 py-0.5 text-[10px] font-semibold text-action">
                              Disematkan
                            </span>
                          {/if}
                        </div>
                        <span class="text-ink-3 tabular-nums">{formatCommsTime(m.created_at)}</span>
                      </div>

                      {#if parentMsg}
                        <p class="mt-1.5 border-l-2 border-action pl-2 text-xs text-ink-2 line-clamp-1">
                          Membalas: {parentMsg.body}
                        </p>
                      {/if}

                      {#if m.is_hidden_by_mod === 1}
                        <p class="mt-2 italic text-ink-3">Pesan disembunyikan oleh moderator.</p>
                      {:else}
                        {#if m.body}
                          <p class="mt-1.5 whitespace-pre-line break-words leading-relaxed text-ink">{m.body}</p>
                        {/if}

                        {#if m.attachment_id}
                          <div class="mt-2 space-y-2">
                            {#if preview}
                              {#if preview.mimeType === "application/pdf"}
                                <iframe
                                  src={preview.url}
                                  title="Pratinjau dokumen PDF"
                                  class="h-72 w-full rounded-[var(--radius-control)] border border-rule bg-raised"
                                ></iframe>
                              {:else}
                                <img
                                  src={preview.url}
                                  alt="Lampiran pesan"
                                  class="max-h-56 rounded-[var(--radius-control)] border border-rule object-contain"
                                />
                              {/if}
                            {/if}

                            <div class="flex flex-wrap items-center gap-2">
                              {#if !preview}
                                <button
                                  type="button"
                                  onclick={() => m.attachment_id && openAttachment(m.attachment_id)}
                                  disabled={previewLoading[m.attachment_id]}
                                  class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-xs font-semibold text-ink hover:bg-sunken"
                                >
                                  <Icon name="eye" size={14} />
                                  <span>{previewLoading[m.attachment_id] ? "Memuat…" : "Pratinjau"}</span>
                                </button>
                              {/if}
                              <button
                                type="button"
                                onclick={() => m.attachment_id && downloadAttachment(m.attachment_id, false)}
                                disabled={savingAttachment[m.attachment_id]}
                                class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-xs font-semibold text-action hover:bg-sunken"
                              >
                                <Icon name="paperclip" size={14} />
                                <span>{savingAttachment[m.attachment_id] ? "Menyimpan…" : "Unduh"}</span>
                              </button>
                              <button
                                type="button"
                                onclick={() => m.attachment_id && downloadAttachment(m.attachment_id, true)}
                                disabled={savingAttachment[m.attachment_id]}
                                class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-xs font-semibold text-ink-2 hover:bg-sunken hover:text-ink"
                              >
                                <span>Buka</span>
                              </button>
                            </div>

                            {#if savedPaths[m.attachment_id]}
                              <p role="status" class="text-[11px] font-medium text-present-ink break-all">
                                Tersimpan: {savedPaths[m.attachment_id]}
                              </p>
                            {/if}
                          </div>
                        {/if}

                        <div class="mt-2.5 flex flex-wrap items-center gap-2 text-xs">
                          {#if m.is_pinned === 1 || m.is_today_banner === 1 || activeChannel.kind === "school_announcement"}
                            <button
                              type="button"
                              onclick={() => comms.ackChannelMessage(activeChannel.id, m.id)}
                              class="inline-flex min-h-9 items-center gap-1 rounded-[var(--radius-control)] border px-2.5 font-semibold transition-colors {acked
                                ? 'border-present bg-present-soft text-present-ink'
                                : 'border-rule bg-raised text-ink-2 hover:bg-sunken'}"
                            >
                              <Icon name="check-double" size={14} />
                              <span>Mengerti{ackCount ? ` (${ackCount})` : ""}</span>
                            </button>
                          {/if}

                          {#if canPost(activeChannel)}
                            <button
                              type="button"
                              onclick={() => (replyTo = m)}
                              class="inline-flex min-h-9 items-center rounded-[var(--radius-control)] px-2 font-semibold text-ink-2 hover:bg-sunken hover:text-ink"
                            >
                              Balas
                            </button>
                          {/if}

                          {#if !mine}
                            <button
                              type="button"
                              onclick={() => {
                                reportMsgId = m.id;
                                reportPreview = m.body;
                                reportOpen = true;
                              }}
                              class="inline-flex min-h-9 items-center gap-1 rounded-[var(--radius-control)] px-2 font-semibold text-ink-3 hover:bg-sunken hover:text-absent-ink"
                            >
                              <Icon name="flag" size={12} />
                              <span>Laporkan</span>
                            </button>
                          {/if}

                          {#if canModerate(activeChannel)}
                            <button
                              type="button"
                              onclick={() => togglePin(m, true)}
                              class="inline-flex min-h-9 items-center rounded-[var(--radius-control)] px-2 font-semibold text-ink-2 hover:bg-sunken"
                            >
                              {m.is_today_banner === 1 ? "Lepas Info Hari Ini" : "Jadikan Info Hari Ini"}
                            </button>
                            <button
                              type="button"
                              onclick={() => hideMessage(m)}
                              class="inline-flex min-h-9 items-center rounded-[var(--radius-control)] px-2 font-semibold text-absent-ink hover:bg-absent-soft"
                            >
                              Sembunyikan
                            </button>
                            {#if !mine}
                              <button
                                type="button"
                                onclick={() => muteStudent(m)}
                                class="inline-flex min-h-9 items-center rounded-[var(--radius-control)] px-2 font-semibold text-ink-2 hover:bg-sunken"
                              >
                                Bisukan 24j
                              </button>
                            {/if}
                          {/if}
                        </div>
                      {/if}
                    </li>
                  {/each}
                </ol>
              {/if}
            </div>

            {#if typingInfo}
              <p class="px-4 pb-1 text-xs italic text-ink-3">{typingInfo.name} sedang mengetik…</p>
            {/if}

            {#if canPost(activeChannel)}
              <form onsubmit={submitChannelMsg} class="space-y-2 border-t border-rule p-3.5">
                {#if replyTo}
                  <div class="flex items-center justify-between gap-2 rounded-[var(--radius-control)] bg-sunken px-3 py-1.5 text-xs">
                    <span class="truncate text-ink-2">Membalas: {replyTo.body}</span>
                    <button type="button" onclick={() => (replyTo = null)} class="font-semibold text-ink">Batal</button>
                  </div>
                {/if}
                {#if pendingFile}
                  <div class="flex items-center justify-between gap-2 rounded-[var(--radius-control)] bg-sunken px-3 py-1.5 text-xs">
                    <span class="truncate font-semibold">{pendingFile.name}</span>
                    <button type="button" onclick={() => (pendingFile = null)} class="font-semibold text-absent-ink">Hapus</button>
                  </div>
                {/if}
                {#if canModerate(activeChannel)}
                  <div class="flex flex-wrap gap-4 px-1 text-xs text-ink-2">
                    <label class="inline-flex items-center gap-1.5 font-medium">
                      <input type="checkbox" bind:checked={sendPin} class="accent-action" />
                      <span>Sematkan pesan</span>
                    </label>
                    <label class="inline-flex items-center gap-1.5 font-medium">
                      <input type="checkbox" bind:checked={sendBanner} class="accent-action" />
                      <span>Tampilkan di Info Hari Ini</span>
                    </label>
                  </div>
                {/if}
                <div class="flex items-end gap-2">
                  {#if canModerate(activeChannel)}
                    <label
                      for="channel-file"
                      aria-label="Lampirkan berkas"
                      class="flex size-12 shrink-0 cursor-pointer items-center justify-center rounded-[var(--radius-control)] border border-rule bg-ground text-ink-2 hover:bg-sunken hover:text-ink"
                    >
                      <Icon name="paperclip" size={18} />
                      <input
                        id="channel-file"
                        type="file"
                        accept="application/pdf,image/jpeg,image/png"
                        onchange={onChannelFileChange}
                        class="sr-only"
                      />
                    </label>
                  {/if}
                  <label for="channel-msg" class="sr-only">Tulis pesan saluran</label>
                  <textarea
                    id="channel-msg"
                    bind:value={channelBody}
                    maxlength="2000"
                    rows="1"
                    onkeydown={onComposerKeydown}
                    oninput={onComposerInput}
                    placeholder="Tulis pesan di {activeChannel.title}…"
                    class="{field} min-h-12 flex-1 resize-y py-2.5"
                  ></textarea>
                  <button
                    type="submit"
                    disabled={sendingChannel || (!channelBody.trim() && !pendingFile)}
                    aria-label="Kirim pesan"
                    class="{primary} size-12 shrink-0 !px-0"
                  >
                    <Icon name="send" size={18} />
                  </button>
                </div>
              </form>
            {:else}
              <p class="border-t border-rule bg-sunken px-4 py-3 text-center text-xs font-medium text-ink-2">
                {activeChannel.kind === "school_announcement"
                  ? "Saluran pengumuman resmi bersifat satu arah (hanya baca)."
                  : "Obrolan saluran sedang dikunci oleh guru."}
              </p>
            {/if}
          {/if}
        </section>
      </div>

    <!-- TAB 2: DISKUSI KEHADIRAN (Pillar 1) -->
    {:else if tab === "diskusi"}
      <div class="grid gap-4 {isStaffOrTeacher ? 'lg:grid-cols-[320px_1fr]' : ''}">
        <section
          aria-label="Daftar diskusi kehadiran"
          class="space-y-2 {mobileShowDetail && selectedThreadId ? (isStaffOrTeacher ? 'hidden lg:block' : 'hidden') : 'block'}"
        >
          {#if comms.threads.length === 0}
            <p class={empty}>Belum ada diskusi izin atau sanggah kehadiran.</p>
          {:else}
            <ul class="divide-y divide-rule overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
              {#each comms.threads as th (th.id)}
                {@const active = selectedThreadId === th.id}
                <li>
                  <button
                    type="button"
                    onclick={() => selectThread(th.id)}
                    class="flex min-h-16 w-full items-center justify-between gap-3 px-4 py-3 text-left transition-colors {active
                      ? 'bg-action-soft/45'
                      : 'hover:bg-sunken'}"
                  >
                    <div class="min-w-0">
                      <p class="truncate text-sm font-bold text-ink">
                        {th.kind === "lesson_inquiry" ? "Sanggah Kehadiran" : `Pengajuan #${th.ref_request_id ?? th.id}`}
                      </p>
                      <p class="truncate text-xs text-ink-2">
                        {th.lesson_date ?? ""}{th.reason_category ? ` · ${INQUIRY_CATEGORY_LABEL[th.reason_category] ?? th.reason_category}` : ""}
                      </p>
                    </div>
                    <span class="shrink-0 rounded-[var(--radius-chip)] bg-sunken px-2 py-0.5 text-[11px] font-semibold text-ink-2">
                      {THREAD_STATUS_LABEL[th.status] ?? th.status}
                    </span>
                  </button>
                </li>
              {/each}
            </ul>
          {/if}
        </section>

        <section
          aria-label="Detail diskusi"
          class="min-h-[460px] rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)] {!mobileShowDetail || !selectedThreadId ? (isStaffOrTeacher ? 'hidden lg:block' : 'hidden') : 'block'}"
        >
          {#if !selectedThreadId}
            <p class="py-10 text-center text-sm text-ink-2">Pilih diskusi untuk melihat pesan.</p>
          {:else}
            <div class="mb-2 {isStaffOrTeacher ? 'lg:hidden' : ''}">
              <button
                type="button"
                onclick={() => (mobileShowDetail = false)}
                class="inline-flex min-h-10 items-center gap-1 text-xs font-semibold text-action"
              >
                <Icon name="back" size={16} />
                <span>Daftar diskusi</span>
              </button>
            </div>
            <ThreadPanel threadId={selectedThreadId} />
          {/if}
        </section>
      </div>

    <!-- TAB 3: NOTIFIKASI -->
    {:else if tab === "notifikasi"}
      <section aria-label="Pusat notifikasi" class="space-y-3">
        <div class="flex flex-wrap items-center justify-between gap-2 rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
          <div>
            <h2 class="text-sm font-bold text-ink">Notifikasi ({comms.unreadCount} belum dibaca)</h2>
            <p class="text-xs text-ink-2">Status baca tersinkron otomatis di perangkat Desktop dan Ponsel.</p>
          </div>
          <div class="flex flex-wrap gap-2">
            {#if isStaffOrTeacher}
              <button type="button" onclick={toggleTeachingDnd} class="{secondary} !h-10 px-3 text-xs">
                Mode Mengajar: {comms.prefs?.teaching_dnd === 1 ? "Aktif (DND)" : "Nonaktif"}
              </button>
            {/if}
            {#if comms.unreadCount > 0}
              <button type="button" onclick={() => comms.markAllNotificationsRead()} class="{primary} !h-10 px-3 text-xs">
                Tandai semua dibaca
              </button>
            {/if}
          </div>
        </div>

        {#if comms.notifications.length === 0}
          <p class={empty}>Belum ada notifikasi baru.</p>
        {:else}
          <ul class="divide-y divide-rule overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
            {#each comms.notifications as n (n.id)}
              <li>
                <button
                  type="button"
                  onclick={() => openNotif(n)}
                  class="flex w-full items-start justify-between gap-3 px-4 py-3.5 text-left transition-colors hover:bg-sunken {n.is_read === 0
                    ? 'bg-action-soft/20'
                    : ''}"
                >
                  <div class="min-w-0">
                    <p class="flex items-center gap-2 text-sm font-bold text-ink">
                      {#if n.is_read === 0}
                        <span aria-hidden="true" class="size-2 shrink-0 rounded-full bg-action"></span>
                      {/if}
                      <span class="truncate">{n.title}</span>
                    </p>
                    <p class="mt-0.5 text-xs text-ink-2">{n.safe_preview}</p>
                  </div>
                  <span class="shrink-0 text-[11px] text-ink-3 tabular-nums">{formatCommsTime(n.created_at)}</span>
                </button>
              </li>
            {/each}
          </ul>
        {/if}
      </section>

    <!-- TAB 4: LAPORAN KEAMANAN (Teacher/Wali/Admin/TU) -->
    {:else if tab === "laporan" && isStaffOrTeacher}
      <section aria-label="Antrean laporan keamanan" class="space-y-3">
        {#if comms.reports.length === 0}
          <p class={empty}>Tidak ada laporan keamanan yang menunggu tinjauan.</p>
        {:else}
          <ul class="space-y-3">
            {#each comms.reports as rep (rep.id)}
              {@const snap = parseSnapshot(rep)}
              <li class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <span class="text-sm font-bold text-ink">
                    {REPORT_CATEGORY_LABEL[rep.category] ?? rep.category}
                  </span>
                  <span
                    class="rounded-[var(--radius-chip)] px-2.5 py-0.5 text-[11px] font-semibold {rep.route_scope === 'admin_only'
                      ? 'bg-absent-soft text-absent-ink'
                      : 'bg-late-soft text-late-ink'}"
                  >
                    {rep.route_scope === "admin_only" ? "Khusus Admin TU" : "Wali Kelas & TU"}
                  </span>
                </div>

                {#if snap.body}
                  <p class="mt-2 rounded-[var(--radius-control)] border border-rule bg-ground px-3 py-2 text-sm text-ink">
                    “{snap.body}”
                  </p>
                {/if}
                {#if rep.note}
                  <p class="mt-1.5 text-xs text-ink-2">Catatan pelapor: {rep.note}</p>
                {/if}

                {#if activeReportId === rep.id}
                  <form onsubmit={(e) => submitResolve(e, rep.id)} class="mt-3 space-y-3 border-t border-rule pt-3">
                    <div class="flex flex-wrap gap-3 text-xs font-semibold">
                      <label class="inline-flex items-center gap-1.5">
                        <input type="radio" name="outcome-{rep.id}" value="action_taken" bind:group={resolveOutcome} class="accent-action" />
                        <span>Ambil tindakan</span>
                      </label>
                      <label class="inline-flex items-center gap-1.5">
                        <input type="radio" name="outcome-{rep.id}" value="dismissed" bind:group={resolveOutcome} class="accent-action" />
                        <span>Abaikan / tidak terbukti</span>
                      </label>
                    </div>

                    {#if resolveOutcome === "action_taken"}
                      <div class="flex flex-wrap gap-4 text-xs text-ink-2">
                        <label class="inline-flex items-center gap-1.5">
                          <input type="checkbox" bind:checked={resolveHide} class="accent-action" />
                          <span>Sembunyikan pesan</span>
                        </label>
                        {#if snap.attachment_id}
                          <label class="inline-flex items-center gap-1.5">
                            <input type="checkbox" bind:checked={resolveQuarantine} class="accent-action" />
                            <span>Karantina lampiran</span>
                          </label>
                        {/if}
                        {#if rep.route_scope === "homeroom_staff"}
                          <label class="inline-flex items-center gap-1.5">
                            <input type="checkbox" bind:checked={resolveMute} class="accent-action" />
                            <span>Bisukan siswa 24 jam</span>
                          </label>
                        {/if}
                      </div>
                    {/if}

                    <div>
                      <label for="resolve-note-{rep.id}" class="sr-only">Catatan penyelesaian</label>
                      <input
                        id="resolve-note-{rep.id}"
                        type="text"
                        required
                        bind:value={resolveNote}
                        maxlength="500"
                        placeholder="Tulis catatan hasil tinjauan (wajib)"
                        class={field}
                      />
                    </div>

                    {#if resolveError}
                      <p role="alert" class={alert}>{resolveError}</p>
                    {/if}

                    <div class="flex gap-2">
                      <button type="button" onclick={() => (activeReportId = null)} class="{secondary} !h-10 px-3 text-xs">
                        Batal
                      </button>
                      <button type="submit" disabled={resolving} class="{destructive} !h-10 px-3 text-xs">
                        {resolving ? "Menyimpan…" : "Selesaikan laporan"}
                      </button>
                    </div>
                  </form>
                {:else}
                  <div class="mt-3">
                    <button
                      type="button"
                      onclick={() => {
                        activeReportId = rep.id;
                        resolveOutcome = "action_taken";
                        resolveNote = "";
                        resolveHide = true;
                        resolveQuarantine = Boolean(snap.attachment_id);
                        resolveMute = false;
                        resolveError = "";
                      }}
                      class="{secondary} !h-10 px-3 text-xs"
                    >
                      Tinjau & selesaikan
                    </button>
                  </div>
                {/if}
              </li>
            {/each}
          </ul>
        {/if}
      </section>
    {/if}
  {/if}
</main>

{#if isStaffOrTeacher}
  {#if !isAdminOnly}
    <AppNav items={teacherNav()} />
  {/if}
{:else}
  <BottomNav />
{/if}

<ReportModal
  bind:open={reportOpen}
  targetKind="channel_message"
  targetMessageId={reportMsgId}
  previewText={reportPreview}
/>
