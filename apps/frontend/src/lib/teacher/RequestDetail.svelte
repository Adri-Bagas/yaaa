<script lang="ts">
  import { api, apiBlob } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { comms } from "$lib/comms.svelte";
  import ThreadPanel from "$lib/comms/ThreadPanel.svelte";
  import { REQUEST_KIND, REQUEST_STATUS, fullDate, type ReviewRequest } from "$lib/teacher";
  import StatusChip from "$lib/ui/StatusChip.svelte";
  import { alert, destructive, field, primary, secondary } from "$lib/ui/form";

  // One excused/sick request: who, when, why, the proof, and approve / reject with a reason
  let { id, onreviewed }: { id: number; onreviewed?: (r: ReviewRequest) => void } = $props();

  let req = $state<ReviewRequest | null>(null);
  let error = $state("");
  let fileUrl = $state<string | null>(null);
  let fileError = $state("");
  let rejecting = $state(false);
  let rejectReason = $state("");
  let busy = $state(false);
  let actionError = $state("");
  let outcome = $state<ReviewRequest | null>(null);
  const leaveThread = $derived(
    req ? comms.threads.find((t) => t.kind === "leave_request" && t.ref_request_id === req?.id) ?? null : null,
  );

  $effect(() => {
    void id;
    req = null;
    error = "";
    outcome = null;
    rejecting = false;
    rejectReason = "";
    actionError = "";
    fileError = "";
    let url: string | null = null;
    fileUrl = null;
    api<ReviewRequest>(`/teacher/requests/${id}`)
      .then(async (r) => {
        req = r;
        if (!r.has_file) return;
        try {
          url = URL.createObjectURL(await apiBlob(`/teacher/requests/${id}/file`));
          fileUrl = url;
        } catch (e) {
          handleError(e, (m) => (fileError = m));
        }
      })
      .catch((e) => handleError(e, (m) => (error = m)));
    return () => {
      if (url) URL.revokeObjectURL(url);
    };
  });

  async function review(action: "approve" | "reject") {
    actionError = "";
    if (action === "reject" && !rejectReason.trim()) {
      actionError = "Tulis alasan penolakan agar siswa tahu yang perlu diperbaiki";
      return;
    }
    busy = true;
    try {
      const r = await api<ReviewRequest>(`/teacher/requests/${id}/${action}`, {
        method: "POST",
        body: JSON.stringify(action === "reject" ? { reason: rejectReason.trim() } : {}),
      });
      req = r;
      outcome = r;
      onreviewed?.(r);
    } catch (e) {
      handleError(e, (m) => (actionError = m));
    } finally {
      busy = false;
    }
  }
</script>

{#if error}
  <p role="alert" class="m-5 {alert}">{error}</p>
{:else if !req}
  <p class="p-5 text-sm text-ink-2">Memuat pengajuan…</p>
{:else}
  <article class="flex flex-col gap-5 px-5 pt-5 pb-8">
    <header>
      <div class="flex items-start justify-between gap-3">
        <h2 class="min-w-0 text-lg font-bold break-words">{req.student?.name}</h2>
        <StatusChip status={req.kind} label={REQUEST_KIND[req.kind]} />
      </div>
      <p class="mt-1 text-sm text-ink-2">
        {[req.student && `NIS ${req.student.nis}`, req.study_group && `Kelas ${req.study_group}`].filter(Boolean).join(" · ")}
      </p>
    </header>

    <dl class="grid grid-cols-[96px_1fr] gap-x-3 gap-y-3 border-y border-rule py-4 text-sm">
      <dt class="text-ink-2">Tanggal</dt>
      <dd class="font-semibold">
        {fullDate(req.start_date)}{req.end_date !== req.start_date ? ` sampai ${fullDate(req.end_date)}` : ""}
        <span class="block font-normal text-ink-3">{req.days} hari</span>
      </dd>
      <dt class="text-ink-2">Alasan</dt>
      <dd class="break-words whitespace-pre-line">{req.reason}</dd>
      <dt class="text-ink-2">Status</dt>
      <dd class="font-semibold">
        {REQUEST_STATUS[req.status]}{req.closed_by ? ` oleh ${req.closed_by}` : ""}
        {#if req.reject_reason}<span class="block font-normal text-ink-2">{req.reject_reason}</span>{/if}
      </dd>
    </dl>

    <section aria-labelledby="bukti-{req.id}">
      <h3 id="bukti-{req.id}" class="text-sm font-semibold text-ink-2">Surat atau bukti</h3>
      {#if !req.has_file}
        <p class="mt-2 rounded-[var(--radius-card)] border border-dashed border-rule p-4 text-sm text-ink-2">Siswa tidak melampirkan bukti</p>
      {:else if fileError}
        <p role="alert" class="mt-2 {alert}">{fileError}</p>
      {:else if !fileUrl}
        <p class="mt-2 text-sm text-ink-2">Memuat bukti…</p>
      {:else}
        <div class="mt-2 overflow-hidden rounded-[var(--radius-card)] border border-rule bg-sunken">
          {#if req.file_type === "application/pdf"}
            <iframe src={fileUrl} title="Bukti pengajuan {req.student?.name}" class="h-[420px] w-full bg-raised"></iframe>
          {:else}
            <img src={fileUrl} alt="Bukti pengajuan {req.student?.name}" class="mx-auto max-h-[480px] min-h-24 w-auto object-contain" />
          {/if}
        </div>
        <a href={fileUrl} target="_blank" rel="noopener" download="bukti-{req.id}" class="mt-1 inline-flex h-11 items-center text-sm font-semibold text-action hover:underline">Buka file di tab baru</a>
      {/if}
    </section>

    {#if outcome}
      <p role="status" class="rounded-[var(--radius-control)] bg-sunken p-3 text-sm">
        {#if outcome.status === "accepted"}
          <span class="font-semibold">Disetujui.</span> {outcome.written ?? 0} jam pelajaran dicatat {REQUEST_KIND[outcome.kind].toLowerCase()}{outcome.kept ? `; ${outcome.kept} tidak diubah karena siswa sudah hadir atau sudah tercatat` : ""}
        {:else}
          <span class="font-semibold">Ditolak.</span> Siswa melihat alasanmu di daftar pengajuannya
        {/if}
      </p>
    {/if}

    {#if req.status === "on_review"}
      {#if rejecting}
        <form class="flex flex-col gap-3" onsubmit={(e) => (e.preventDefault(), review("reject"))}>
          <label class="flex flex-col gap-1.5">
            <span class="text-sm font-semibold">Alasan penolakan</span>
            <textarea bind:value={rejectReason} required maxlength="500" rows="3" placeholder="Contoh: mohon lampirkan surat dari orang tua" class="{field} h-auto py-3"></textarea>
          </label>
          {#if actionError}<p role="alert" class={alert}>{actionError}</p>{/if}
          <div class="flex gap-3">
            <button type="submit" disabled={busy} class="{destructive} flex-1">{busy ? "Mengirim…" : "Tolak pengajuan"}</button>
            <button type="button" onclick={() => ((rejecting = false), (actionError = ""))} class={secondary}>Batal</button>
          </div>
        </form>
      {:else}
        {#if actionError}<p role="alert" class={alert}>{actionError}</p>{/if}
        <div class="flex flex-col gap-3 sm:flex-row">
          <button type="button" disabled={busy} onclick={() => review("approve")} class="{primary} flex-1">{busy ? "Menyimpan…" : "Setujui"}</button>
          <button type="button" disabled={busy} onclick={() => (rejecting = true)} class="{destructive} flex-1">Tolak</button>
        </div>
        <p class="text-[13px] text-ink-3">Menyetujui mencatat {REQUEST_KIND[req.kind].toLowerCase()} di semua jam pelajarannya pada tanggal itu, kecuali yang sudah hadir</p>
      {/if}
    {/if}

    {#if comms.available && leaveThread}
      <section aria-labelledby="diskusi-{req.id}" class="border-t border-rule pt-4">
        <h3 id="diskusi-{req.id}" class="mb-3 text-sm font-semibold text-ink-2">Diskusi & Klarifikasi</h3>
        <ThreadPanel threadId={leaveThread.id} compact />
      </section>
    {/if}
  </article>
{/if}
