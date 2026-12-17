<script lang="ts">
  import {
    comms,
    commsErrorMessage,
    formatCommsTime,
    INQUIRY_CATEGORY_LABEL,
    isOutsideSchoolHoursWIB,
    THREAD_STATUS_LABEL,
    type Attachment,
  } from "$lib/comms.svelte";
  import { session } from "$lib/session.svelte";
  import { alert, field, primary, secondary } from "$lib/ui/form";
  import Icon from "$lib/ui/Icon.svelte";
  import ReportModal from "./ReportModal.svelte";

  let {
    threadId,
    compact = false,
  }: {
    threadId: number;
    compact?: boolean;
  } = $props();

  let loading = $state(false);
  let loadError = $state("");
  let body = $state("");
  let pendingFile = $state<File | null>(null);
  let sending = $state(false);
  let sendError = $state("");

  let clarifyOpen = $state(false);
  let clarifyNote = $state("");
  let closeOpen = $state(false);
  let closeReason = $state("");
  let actionBusy = $state(false);

  let reportOpen = $state(false);
  let reportMsgId = $state(0);
  let reportPreview = $state("");

  let previews = $state<Record<string, { url: string; mimeType: string }>>({});
  let previewLoading = $state<Record<string, boolean>>({});
  let savedPaths = $state<Record<string, string>>({});
  let savingAttachment = $state<Record<string, boolean>>({});

  const thread = $derived(comms.threads.find((t) => t.id === threadId) ?? null);
  const messages = $derived(comms.threadMessages[threadId] ?? []);
  const attachments = $derived(comms.threadAttachments[threadId] ?? []);
  const canWrite = $derived(comms.threadCanWrite[threadId] ?? false);
  const myUserId = $derived(comms.status.userId ?? session.user?.id ?? 0);
  const isTeacher = $derived(
    (session.user?.roles ?? comms.status.roles).some((r) => r === "teacher" || r === "homeroom"),
  );
  const isStudentOwner = $derived(thread !== null && myUserId === thread.student_user_id);
  const outsideHours = $derived(isOutsideSchoolHoursWIB());
  const typingInfo = $derived(comms.typingByScope[`thread:${threadId}`]);

  let lastTypingSentAt = 0;

  $effect(() => {
    const id = threadId;
    if (!id || !comms.status.connected) return;
    loading = true;
    loadError = "";
    comms
      .loadThreadHistory(id)
      .then((res) => {
        const last = res.messages?.at(-1);
        if (last) void comms.syncReadCursor("thread", id, last.id);
      })
      .catch((e) => (loadError = commsErrorMessage(e)))
      .finally(() => (loading = false));
  });

  function attachmentFor(id: string | null): Attachment | undefined {
    if (!id) return undefined;
    return attachments.find((a) => a.id === id);
  }

  async function openAttachment(attId: string) {
    if (previews[attId] || previewLoading[attId]) return;
    previewLoading = { ...previewLoading, [attId]: true };
    sendError = "";
    try {
      const res = await comms.downloadFileAsObjectUrl(attId);
      previews = { ...previews, [attId]: res };
    } catch (e) {
      sendError = commsErrorMessage(e);
    } finally {
      previewLoading = { ...previewLoading, [attId]: false };
    }
  }

  async function downloadAttachment(attId: string, filename?: string, openAfter = false) {
    if (savingAttachment[attId]) return;
    savingAttachment = { ...savingAttachment, [attId]: true };
    sendError = "";
    try {
      const saved = await comms.saveAttachment(attId, filename, openAfter);
      savedPaths = { ...savedPaths, [attId]: saved.path };
    } catch (e) {
      sendError = commsErrorMessage(e);
    } finally {
      savingAttachment = { ...savingAttachment, [attId]: false };
    }
  }

  function onFileSelected(e: Event) {
    const input = e.currentTarget as HTMLInputElement;
    const picked = input.files?.[0] ?? null;
    if (!picked) {
      pendingFile = null;
      return;
    }
    const allowed =
      thread?.kind === "lesson_inquiry"
        ? ["image/jpeg", "image/png"]
        : ["application/pdf", "image/jpeg", "image/png"];
    if (!allowed.includes(picked.type)) {
      sendError =
        thread?.kind === "lesson_inquiry"
          ? "Sanggah kehadiran hanya menerima gambar JPG atau PNG."
          : "Lampiran pengajuan mendukung PDF, JPG, atau PNG.";
      input.value = "";
      pendingFile = null;
      return;
    }
    if (picked.size > 5 * 1024 * 1024) {
      sendError = "Ukuran lampiran maksimal 5 MB.";
      input.value = "";
      pendingFile = null;
      return;
    }
    sendError = "";
    pendingFile = picked;
  }

  async function submitMessage(e?: Event) {
    e?.preventDefault();
    if (sending || !canWrite) return;
    const text = body.trim();
    if (!text && !pendingFile) return;

    sending = true;
    sendError = "";
    try {
      let attachmentId: string | null = null;
      if (pendingFile && thread) {
        const scopeKind = thread.kind === "lesson_inquiry" ? "lesson_inquiry" : "leave_request";
        const att = await comms.uploadFile(scopeKind, thread.id, pendingFile);
        attachmentId = att.id;
      }
      await comms.sendThreadMessage(threadId, text, attachmentId);
      body = "";
      pendingFile = null;
      void comms.sendTyping("thread", threadId, false);
    } catch (err) {
      sendError = commsErrorMessage(err);
    } finally {
      sending = false;
    }
  }

  function onComposerKeydown(e: KeyboardEvent) {
    if (e.key === "Enter" && !e.shiftKey && !e.isComposing) {
      e.preventDefault();
      void submitMessage();
    }
  }

  function onComposerInput() {
    const now = Date.now();
    if (now - lastTypingSentAt > 2000) {
      lastTypingSentAt = now;
      void comms.sendTyping("thread", threadId, true);
    }
  }

  async function sendClarification(e: SubmitEvent) {
    e.preventDefault();
    if (actionBusy) return;
    actionBusy = true;
    sendError = "";
    try {
      await comms.flagThreadClarification(threadId, clarifyNote.trim());
      clarifyNote = "";
      clarifyOpen = false;
    } catch (err) {
      sendError = commsErrorMessage(err);
    } finally {
      actionBusy = false;
    }
  }

  async function sendCloseNoChange(e: SubmitEvent) {
    e.preventDefault();
    if (actionBusy || !closeReason.trim()) return;
    actionBusy = true;
    sendError = "";
    try {
      await comms.closeInquiryNoChange(threadId, closeReason.trim());
      closeReason = "";
      closeOpen = false;
    } catch (err) {
      sendError = commsErrorMessage(err);
    } finally {
      actionBusy = false;
    }
  }

  function statusTone(status: string): string {
    if (status === "resolved_approved" || status === "resolved_corrected") {
      return "bg-present-soft text-present-ink";
    }
    if (status === "resolved_rejected") return "bg-absent-soft text-absent-ink";
    if (status === "needs_clarification") return "bg-late-soft text-late-ink";
    if (status === "open") return "bg-action-soft text-action";
    return "bg-sunken text-ink-2";
  }
</script>

<div class="flex flex-col {compact ? 'gap-3' : 'h-full gap-4'}">
  {#if thread}
    <div class="flex flex-wrap items-center justify-between gap-2 border-b border-rule pb-3">
      <div class="min-w-0">
        <p class="text-sm font-bold text-ink">
          {thread.kind === "lesson_inquiry" ? "Sanggah Kehadiran" : "Diskusi Pengajuan"}
          {#if thread.lesson_date}
            <span class="font-normal text-ink-2">· {thread.lesson_date}</span>
          {/if}
        </p>
        {#if thread.reason_category}
          <p class="text-xs text-ink-2">
            {INQUIRY_CATEGORY_LABEL[thread.reason_category] ?? thread.reason_category}
          </p>
        {/if}
      </div>
      <span class="rounded-[var(--radius-chip)] px-2.5 py-0.5 text-xs font-semibold {statusTone(thread.status)}">
        {THREAD_STATUS_LABEL[thread.status] ?? thread.status}
      </span>
    </div>
  {/if}

  {#if outsideHours && canWrite}
    <p class="rounded-[var(--radius-control)] border border-rule bg-sunken px-3 py-2 text-xs text-ink-2">
      Di luar jam sekolah (06.30–16.00 WIB). Pesan tetap terkirim; guru membalas saat sempat atau di jam sekolah.
    </p>
  {/if}

  {#if loadError}
    <p role="alert" class={alert}>{loadError}</p>
  {:else if loading && messages.length === 0}
    <p class="py-4 text-sm text-ink-2">Memuat riwayat diskusi…</p>
  {:else if messages.length === 0}
    <p class="rounded-[var(--radius-control)] border border-dashed border-rule p-4 text-center text-sm text-ink-2">
      Belum ada pesan pada diskusi ini.
    </p>
  {:else}
    <ol class="flex flex-col gap-2.5 {compact ? 'max-h-80 overflow-y-auto pr-1' : 'flex-1 overflow-y-auto pr-1'}">
      {#each messages as m (m.id)}
        {#if m.is_system_event === 1}
          <li class="my-1 text-center">
            <span class="inline-block rounded-[var(--radius-chip)] bg-sunken px-3 py-1 text-xs font-medium text-ink-2">
              {m.body} · {formatCommsTime(m.created_at)}
            </span>
          </li>
        {:else}
          {@const mine = m.sender_user_id === myUserId}
          {@const att = attachmentFor(m.attachment_id)}
          {@const preview = m.attachment_id ? previews[m.attachment_id] : undefined}
          <li class="flex flex-col {mine ? 'items-end' : 'items-start'}">
            <div
              class="max-w-[90%] rounded-[var(--radius-card)] border px-3.5 py-2.5 text-sm {mine
                ? 'border-action/30 bg-action-soft/35 text-ink'
                : 'border-rule bg-raised text-ink'}"
            >
              <div class="mb-1 flex items-center justify-between gap-3 text-[11px] text-ink-3">
                <span class="font-semibold text-ink-2">
                  {mine ? "Anda" : m.sender_name ?? comms.senderNames[m.sender_user_id] ?? `Pengguna #${m.sender_user_id}`}
                </span>
                <span class="tabular-nums">{formatCommsTime(m.created_at)}</span>
              </div>

              {#if m.body}
                <p class="whitespace-pre-line break-words leading-relaxed">{m.body}</p>
              {/if}

              {#if m.attachment_id}
                <div class="mt-2 space-y-2">
                  {#if att?.is_quarantined === 1}
                    <span class="inline-flex items-center gap-1 rounded-[var(--radius-chip)] bg-absent-soft px-2 py-1 text-xs font-semibold text-absent-ink">
                      Lampiran dikarantina
                    </span>
                  {:else}
                    {#if preview}
                      {#if preview.mimeType === "application/pdf"}
                        <iframe
                          src={preview.url}
                          title={att?.original_name ?? "Pratinjau PDF"}
                          class="h-64 w-full rounded-[var(--radius-control)] border border-rule bg-raised"
                        ></iframe>
                      {:else}
                        <img
                          src={preview.url}
                          alt={att?.original_name ?? "Lampiran bukti"}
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
                          class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-xs font-semibold text-ink hover:bg-sunken"
                        >
                          <Icon name="eye" size={14} />
                          <span>{previewLoading[m.attachment_id] ? "Memuat…" : "Pratinjau"}</span>
                        </button>
                      {/if}
                      <button
                        type="button"
                        onclick={() => m.attachment_id && downloadAttachment(m.attachment_id, att?.original_name, false)}
                        disabled={savingAttachment[m.attachment_id]}
                        class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-xs font-semibold text-action hover:bg-sunken"
                      >
                        <Icon name="paperclip" size={14} />
                        <span>
                          {savingAttachment[m.attachment_id]
                            ? "Menyimpan…"
                            : `Unduh (${att?.original_name ?? "berkas"})`}
                        </span>
                      </button>
                      <button
                        type="button"
                        onclick={() => m.attachment_id && downloadAttachment(m.attachment_id, att?.original_name, true)}
                        disabled={savingAttachment[m.attachment_id]}
                        class="inline-flex min-h-10 items-center gap-1.5 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-xs font-semibold text-ink-2 hover:bg-sunken hover:text-ink"
                      >
                        <span>Buka</span>
                      </button>
                    </div>

                    {#if savedPaths[m.attachment_id]}
                      <p role="status" class="text-[11px] font-medium text-present-ink break-all">
                        Tersimpan: {savedPaths[m.attachment_id]}
                      </p>
                    {/if}
                  {/if}
                </div>
              {/if}

              {#if !mine}
                <div class="mt-1.5 flex justify-end">
                  <button
                    type="button"
                    onclick={() => {
                      reportMsgId = m.id;
                      reportPreview = m.body;
                      reportOpen = true;
                    }}
                    class="inline-flex items-center gap-1 rounded px-1.5 py-0.5 text-[11px] font-semibold text-ink-3 transition-colors hover:bg-sunken hover:text-absent-ink"
                  >
                    <Icon name="flag" size={12} />
                    <span>Laporkan</span>
                  </button>
                </div>
              {/if}
            </div>
          </li>
        {/if}
      {/each}
    </ol>
  {/if}

  {#if typingInfo}
    <p class="text-xs italic text-ink-3">{typingInfo.name} sedang mengetik…</p>
  {/if}

  {#if sendError}
    <p role="alert" class={alert}>{sendError}</p>
  {/if}

  {#if isTeacher && thread && canWrite}
    <div class="flex flex-wrap gap-2">
      {#if thread.kind === "leave_request"}
        <button
          type="button"
          onclick={() => (clarifyOpen = !clarifyOpen)}
          aria-expanded={clarifyOpen}
          class="{secondary} !h-10 px-3 text-xs"
        >
          Minta klarifikasi
        </button>
      {:else if thread.kind === "lesson_inquiry"}
        <button
          type="button"
          onclick={() => (closeOpen = !closeOpen)}
          aria-expanded={closeOpen}
          class="{secondary} !h-10 px-3 text-xs"
        >
          Tutup tanpa perubahan
        </button>
      {/if}
    </div>

    {#if clarifyOpen}
      <form onsubmit={sendClarification} class="space-y-2 rounded-[var(--radius-control)] border border-rule bg-sunken p-3">
        <label for="clarify-{threadId}" class="block text-xs font-semibold text-ink">
          Catatan untuk siswa
        </label>
        <input
          id="clarify-{threadId}"
          type="text"
          bind:value={clarifyNote}
          maxlength="500"
          placeholder="Contoh: Mohon foto ulang surat izin agar tanggal terlihat jelas"
          class="{field} !h-11 bg-raised"
        />
        <div class="flex justify-end gap-2">
          <button type="button" onclick={() => (clarifyOpen = false)} class="{secondary} !h-10 px-3 text-xs">Batal</button>
          <button type="submit" disabled={actionBusy} class="{primary} !h-10 px-3 text-xs">
            {actionBusy ? "Mengirim…" : "Tandai perlu klarifikasi"}
          </button>
        </div>
      </form>
    {/if}

    {#if closeOpen}
      <form onsubmit={sendCloseNoChange} class="space-y-2 rounded-[var(--radius-control)] border border-rule bg-sunken p-3">
        <label for="close-reason-{threadId}" class="block text-xs font-semibold text-ink">
          Alasan penutupan (wajib)
        </label>
        <input
          id="close-reason-{threadId}"
          type="text"
          required
          bind:value={closeReason}
          maxlength="500"
          placeholder="Contoh: Setelah dicek, siswa tercatat tidak hadir di kelas"
          class="{field} !h-11 bg-raised"
        />
        <div class="flex justify-end gap-2">
          <button type="button" onclick={() => (closeOpen = false)} class="{secondary} !h-10 px-3 text-xs">Batal</button>
          <button type="submit" disabled={actionBusy} class="{primary} !h-10 px-3 text-xs">
            {actionBusy ? "Menutup…" : "Tutup sanggah"}
          </button>
        </div>
      </form>
    {/if}
  {/if}

  {#if canWrite}
    <form onsubmit={submitMessage} class="space-y-2 border-t border-rule pt-3">
      {#if pendingFile}
        <div class="flex items-center justify-between gap-2 rounded-[var(--radius-control)] bg-sunken px-3 py-2 text-xs">
          <span class="truncate font-semibold">{pendingFile.name}</span>
          <button type="button" onclick={() => (pendingFile = null)} class="font-semibold text-absent-ink">Hapus</button>
        </div>
      {/if}
      <div class="flex items-end gap-2">
        {#if isStudentOwner}
          <label
            for="thread-file-{threadId}"
            aria-label="Lampirkan berkas bukti"
            class="flex size-12 shrink-0 cursor-pointer items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
          >
            <Icon name="paperclip" size={18} />
            <input
              id="thread-file-{threadId}"
              type="file"
              accept={thread?.kind === "lesson_inquiry" ? "image/jpeg,image/png" : "application/pdf,image/jpeg,image/png"}
              onchange={onFileSelected}
              class="sr-only"
            />
          </label>
        {/if}
        <label for="thread-msg-{threadId}" class="sr-only">Tulis pesan</label>
        <textarea
          id="thread-msg-{threadId}"
          bind:value={body}
          maxlength="1000"
          rows="1"
          onkeydown={onComposerKeydown}
          oninput={onComposerInput}
          placeholder="Tulis balasan…"
          class="{field} min-h-12 flex-1 resize-y py-2.5"
        ></textarea>
        <button
          type="submit"
          disabled={sending || (!body.trim() && !pendingFile)}
          aria-label="Kirim pesan"
          class="{primary} size-12 shrink-0 !px-0"
        >
          <Icon name="send" size={18} />
        </button>
      </div>
    </form>
  {:else if thread}
    <p class="rounded-[var(--radius-control)] bg-sunken px-3 py-2 text-center text-xs font-medium text-ink-2">
      Diskusi ini bersifat arsip (hanya baca).
    </p>
  {/if}
</div>

<ReportModal
  bind:open={reportOpen}
  targetKind="thread_message"
  targetMessageId={reportMsgId}
  previewText={reportPreview}
/>
