<script lang="ts">
  import { api } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { REQUEST_KIND, REQUEST_STATUS, dateRange, type ReviewRequest } from "$lib/teacher";
  import { alert, empty } from "$lib/ui/form";

  // A student's own excused/sick requests and what the teacher decided
  let list = $state<ReviewRequest[] | null>(null);
  let error = $state("");

  $effect(() => {
    if (!requireLogin()) return;
    api<ReviewRequest[]>("/attendance-requests")
      .then((l) => (list = l))
      .catch((e) => handleError(e, (m) => (error = m)));
  });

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
          </div>
        </li>
      {/each}
    </ul>
  {/if}
</main>
