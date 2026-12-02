<script lang="ts">
  import { api, type Attendance } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";

  type Filter = "all" | "present" | "leave" | "absent";
  const match: Record<Filter, (a: Attendance) => boolean> = {
    all: () => true,
    present: (a) => a.status === "present" || a.status === "late",
    leave: (a) => a.status === "excused" || a.status === "sick",
    absent: (a) => a.status === "absent",
  };

  let history = $state<Attendance[] | null>(null);
  let error = $state("");
  let filter = $state<Filter>("all");

  // Grouped by month, newest first
  const months = $derived.by(() => {
    const groups = new Map<string, Attendance[]>();
    for (const a of (history ?? []).filter(match[filter])) {
      const key = new Date(a.attendance_date).toLocaleDateString("id-ID", { month: "long", year: "numeric" });
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key)!.push(a);
    }
    return [...groups.entries()];
  });

  $effect(() => {
    if (!requireLogin()) return;
    api<Attendance[]>("/attendances")
      .then((list) => (history = list))
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  const weekday = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { weekday: "short" });
</script>

<svelte:head><title>Riwayat · HadirKu</title></svelte:head>

<PageHeader title="Riwayat presensi">
  <Segmented
    label="Saring status"
    options={[
      { value: "all", label: "Semua" },
      { value: "present", label: "Hadir" },
      { value: "leave", label: "Izin/sakit" },
      { value: "absent", label: "Alpa" },
    ]}
    bind:value={filter}
  />
</PageHeader>

<main class="mx-auto max-w-[430px] pb-12">
  {#if error}
    <p role="alert" class="m-5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if history === null}
    <p class="p-5 text-sm text-ink-2">Memuat riwayat…</p>
  {:else if months.length === 0}
    <p class="m-5 rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center text-sm text-ink-2">
      {history.length ? "Tidak ada presensi dengan status ini" : "Belum ada riwayat presensi"}
    </p>
  {:else}
    {#each months as [month, rows] (month)}
      <section>
        <h2 class="px-5 pt-6 pb-2 text-sm font-semibold text-ink-2">{month}</h2>
        <ul class="border-t border-rule">
          {#each rows as a (a.id)}
            <li class="grid h-16 grid-cols-[68px_1fr_auto] items-center border-b border-rule">
              <span class="pl-5 leading-tight"><span class="block text-lg font-bold">{new Date(a.attendance_date).getDate()}</span><span class="text-[13px] text-ink-3">{weekday(a.attendance_date)}</span></span>
              <span class="truncate border-l border-rule pl-3 font-semibold">{a.subject ?? "Mata pelajaran"}</span>
              {#if a.status === "absent"}
                <a href="/izin?tanggal={a.attendance_date.slice(0, 10)}" aria-label="{STATUS_LABEL[a.status]}, ajukan izin untuk tanggal ini" class="mr-5 inline-flex h-11 items-center gap-1.5 text-[13px] font-semibold">
                  <span class="inline-flex items-center gap-1.5 rounded-[6px] px-2 py-0.5 {STATUS_TONE[a.status]}"><StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}</span>
                  <span class="text-action underline-offset-4 hover:underline">Ajukan izin</span>
                </a>
              {:else}
                <span class="mr-5 inline-flex items-center gap-1.5 rounded-[6px] px-2 py-0.5 text-[13px] font-semibold {STATUS_TONE[a.status]}">
                  <StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}
                </span>
              {/if}
            </li>
          {/each}
        </ul>
      </section>
    {/each}
  {/if}
</main>
