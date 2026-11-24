<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { api } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { REQUEST_KIND, REQUEST_STATUS, dateRange, type ReviewRequest } from "$lib/teacher";
  import RequestDetail from "$lib/teacher/RequestDetail.svelte";
  import { teacherNav } from "$lib/teacher/nav";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import { alert, empty } from "$lib/ui/form";

  const wide = new MediaQuery("min-width: 1024px");
  const nav = teacherNav();

  let view = $state<"on_review" | "closed">("on_review");
  let list = $state<ReviewRequest[] | null>(null);
  let waiting = $state<number | null>(null);
  let error = $state("");
  let selected = $state<number | null>(null);

  async function load() {
    list = null;
    error = "";
    try {
      list = await api<ReviewRequest[]>(`/teacher/requests${view === "closed" ? "?status=closed" : ""}`);
      if (view === "on_review") waiting = list.length;
      if (!list.some((r) => r.id === selected)) selected = list[0]?.id ?? null;
    } catch (e) {
      handleError(e, (m) => (error = m));
    }
  }

  $effect(() => {
    if (!requireRole("teacher")) return;
    void view;
    load();
  });

  function choose(e: MouseEvent, r: ReviewRequest) {
    if (!wide.current) return;
    e.preventDefault();
    selected = r.id;
  }

  // A reviewed request leaves the waiting list; the detail stays open to show the outcome
  function reviewed(r: ReviewRequest) {
    if (waiting !== null) waiting = Math.max(0, waiting - 1);
    if (list) list = list.map((x) => (x.id === r.id ? r : x));
  }

  const day = (iso: string) => new Date(iso);
</script>

<svelte:head><title>Pengajuan · HadirKu Guru</title></svelte:head>

<AppHeader title="Pengajuan izin dan sakit" sub={waiting === null ? "Dari siswa di kelas yang kamu ajar" : waiting ? `${waiting} menunggu persetujuanmu` : "Tidak ada yang menunggu"} {nav}>
  <div class="lg:max-w-[420px]">
    <Segmented
      label="Tampilkan pengajuan"
      options={[
        { value: "on_review", label: "Menunggu" },
        { value: "closed", label: "Selesai" },
      ]}
      bind:value={view}
    />
  </div>
</AppHeader>

<main class="mx-auto max-w-[430px] pb-24 lg:grid lg:max-w-[1280px] lg:grid-cols-[420px_1fr] lg:items-start lg:px-8 lg:pb-12">
  <section aria-label="Daftar pengajuan" class="lg:border-r lg:border-rule">
    {#if error}
      <p role="alert" class="m-5 {alert}">{error}</p>
    {:else if list === null}
      <p class="p-5 text-sm text-ink-2">Memuat pengajuan…</p>
    {:else if list.length === 0}
      <p class="m-5 {empty}">{view === "on_review" ? "Tidak ada pengajuan yang menunggu" : "Belum ada pengajuan yang selesai diproses"}</p>
    {:else}
      <ul class="mt-4 border-t border-rule">
        {#each list as r (r.id)}
          {@const active = wide.current && r.id === selected}
          <li class="relative border-b border-rule {active ? 'bg-raised' : ''}">
            {#if active}<span aria-hidden="true" class="absolute inset-y-0 left-0 w-[3px] bg-action"></span>{/if}
            <a href="/guru/pengajuan/{r.id}" onclick={(e) => choose(e, r)} aria-current={active ? "true" : undefined} class="grid grid-cols-[68px_1fr] transition-colors hover:bg-raised">
              <span class="pt-4 pl-5 leading-tight">
                <span class="block text-lg font-bold">{day(r.start_date).getDate()}</span>
                <span class="text-[13px] text-ink-3">{day(r.start_date).toLocaleDateString("id-ID", { month: "short" })}</span>
              </span>
              <span class="min-w-0 border-l border-rule py-4 pr-5 pl-3">
                <span class="flex items-start justify-between gap-2">
                  <span class="line-clamp-2 font-bold" title={r.student?.name}>{r.student?.name}</span>
                  {#if r.status !== "on_review"}<span class="shrink-0 text-[13px] font-semibold {r.status === 'accepted' ? 'text-present-ink' : 'text-absent-ink'}">{REQUEST_STATUS[r.status]}</span>{/if}
                </span>
                <span class="mt-0.5 block text-sm text-ink-2">{r.study_group ?? "–"} · {REQUEST_KIND[r.kind]} · {r.days > 1 ? `${dateRange(r.start_date, r.end_date)} (${r.days} hari)` : dateRange(r.start_date, r.end_date)}</span>
                <span class="mt-0.5 block truncate text-sm text-ink-3">{r.reason}</span>
                {#if r.has_file}<span class="mt-1 block text-[13px] font-semibold text-ink-2">Ada bukti</span>{/if}
              </span>
            </a>
          </li>
        {/each}
      </ul>
    {/if}
  </section>

  {#if wide.current}
    <section aria-label="Rincian pengajuan" class="min-w-0">
      {#if selected !== null}
        {#key selected}<RequestDetail id={selected} onreviewed={reviewed} />{/key}
      {:else if list?.length}
        <p class="m-8 {empty}">Pilih pengajuan di kiri</p>
      {/if}
    </section>
  {/if}
</main>

<AppNav items={nav} />
