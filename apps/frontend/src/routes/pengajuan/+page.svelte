<script lang="ts">
  import { api } from "$lib/api";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import { handleError, requireLogin } from "$lib/auth";
  import { comms } from "$lib/comms.svelte";
  import ThreadPanel from "$lib/comms/ThreadPanel.svelte";
  import PageHeader from "$lib/PageHeader.svelte";
  import { REQUEST_KIND, REQUEST_STATUS, dateRange, type ReviewRequest } from "$lib/teacher";
  import { alert, empty, textButton } from "$lib/ui/form";

  // A student's own excused/sick requests and what the teacher decided
  let list = $state<ReviewRequest[] | null>(null);
  let error = $state("");
  let pending = $state<ReviewRequest | null>(null);
  let busy = $state(false);
  let note = $state("");
  let expandedThreadReqId = $state<number | null>(null);

  function threadForRequest(requestId: number) {
    return comms.threads.find((t) => t.kind === "leave_request" && t.ref_request_id === requestId);
  }

  const load = () =>
    api<ReviewRequest[]>("/attendance-requests")
      .then((l) => (list = l))
      .catch((e) => handleError(e, (m) => (error = m)));

  $effect(() => {
    if (!requireLogin()) return;
    load();
  });

  async function cancel() {
    const request = pending;
    if (!request) return;
    busy = true;
    error = "";
    note = "";
    try {
      await api(`/attendance-requests/${request.id}/cancel`, { method: "POST" });
      list = (list ?? []).map((r) => (r.id === request.id ? { ...r, status: "cancelled" } : r));
      note = "Pengajuan dibatalkan";
    } catch (e) {
      handleError(e, (m) => (error = m));
    } finally {
      busy = false;
      pending = null;
    }
  }

  const tone: Record<ReviewRequest["status"], string> = {
    on_review: "border border-dashed border-ink-3 text-ink-2",
    accepted: "bg-present-soft text-present-ink",
    rejected: "bg-absent-soft text-absent-ink",
    cancelled: "bg-sunken text-ink-2",
  };
  const day = (iso: string) => new Date(iso);
</script>

<svelte:head><title>Pengajuanmu · HadirKu</title></svelte:head>

<PageHeader title="Pengajuanmu" sub="Izin dan sakit yang pernah kamu kirim" />

<main class="mx-auto max-w-[430px] pb-12">
  {#if error}
    <p role="alert" class="m-5 {alert}">{error}</p>
  {:else if list === null}
    <p class="p-5 text-sm text-ink-2">Memuat pengajuan…</p>
  {:else if list.length === 0}
    <div class="m-5 {empty}">
      <p class="font-semibold text-ink">Belum ada pengajuan</p>
      <a href="/izin" class="mt-3 inline-flex h-12 items-center rounded-[var(--radius-control)] px-4 text-sm font-semibold text-action hover:bg-sunken">Ajukan izin atau sakit</a>
    </div>
  {:else}
    <a href="/izin" class="mx-5 mt-4 flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover">Ajukan izin atau sakit</a>
    {#if note}<p role="status" class="mx-5 mt-3 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{note}</p>{/if}
    <ul class="mt-4 border-t border-rule">
      {#each list as r (r.id)}
        <li class="grid grid-cols-[68px_1fr] border-b border-rule">
          <span class="pt-4 pl-5 leading-tight">
            <span class="block text-lg font-bold">{day(r.start_date).getDate()}</span>
            <span class="text-[13px] text-ink-3">{day(r.start_date).toLocaleDateString("id-ID", { month: "short" })}</span>
          </span>
          <div class="min-w-0 border-l border-rule py-4 pr-5 pl-3">
            <p class="flex items-start justify-between gap-2">
              <span class="font-bold">{REQUEST_KIND[r.kind]} · {dateRange(r.start_date, r.end_date)}</span>
              <span class="shrink-0 rounded-[6px] px-2 py-0.5 text-[13px] font-semibold {tone[r.status]}">{REQUEST_STATUS[r.status]}</span>
            </p>
            <p class="mt-1 line-clamp-2 text-sm text-ink-2">{r.reason}</p>
            {#if r.status === "rejected" && r.reject_reason}
              <p class="mt-2 text-sm"><span class="font-semibold">Alasan ditolak:</span> {r.reject_reason}</p>
            {/if}
            {#if r.closed_by}<p class="mt-1 text-[13px] text-ink-3">Diproses oleh {r.closed_by}</p>{/if}
            <div class="mt-1 flex flex-wrap items-center gap-3">
              {#if r.status === "on_review"}
                <button type="button" disabled={busy} onclick={() => (pending = r)} class="{textButton} -ml-3">Batalkan pengajuan</button>
              {/if}
              {#if comms.available}
                {@const th = threadForRequest(r.id)}
                {#if th}
                  <button
                    type="button"
                    aria-expanded={expandedThreadReqId === r.id}
                    onclick={() => (expandedThreadReqId = expandedThreadReqId === r.id ? null : r.id)}
                    class="inline-flex min-h-11 items-center text-sm font-semibold text-action hover:underline"
                  >
                    {expandedThreadReqId === r.id ? "Tutup diskusi" : "Diskusi pengajuan"}
                  </button>
                {/if}
              {/if}
            </div>
            {#if expandedThreadReqId === r.id}
              {@const th = threadForRequest(r.id)}
              {#if th}
                <div class="mt-3 rounded-[var(--radius-card)] border border-rule bg-ground p-3">
                  <ThreadPanel threadId={th.id} compact />
                </div>
              {/if}
            {/if}
          </div>
        </li>
      {/each}
    </ul>
  {/if}
</main>

<ConfirmDialog
  open={pending !== null}
  title="Batalkan pengajuan?"
  message={pending ? `Pengajuan ${REQUEST_KIND[pending.kind]} ${dateRange(pending.start_date, pending.end_date)} akan ditarik. Kamu bisa mengajukan lagi setelahnya.` : ""}
  confirmLabel="Batalkan pengajuan"
  cancelLabel="Kembali"
  variant="destructive"
  {busy}
  onconfirm={cancel}
/>
