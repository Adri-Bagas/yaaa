<script lang="ts">
  import { api, type Attendance } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";

  const filters = [
    { label: "Semua", match: () => true },
    { label: "Hadir", match: (a: Attendance) => a.status === "present" || a.status === "late" },
    { label: "Izin", match: (a: Attendance) => a.status === "excused" || a.status === "sick" },
    { label: "Alpa", match: (a: Attendance) => a.status === "absent" },
  ];

  let history = $state<Attendance[] | null>(null);
  let error = $state("");
  let active = $state(0);
  const shown = $derived(history?.filter(filters[active].match) ?? []);

  $effect(() => {
    if (!requireLogin()) return;
    api<Attendance[]>("/attendances")
      .then((list) => (history = list))
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  const date = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { day: "numeric", month: "short", year: "numeric" });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Riwayat Presensi" />

    <div class="flex gap-2" role="tablist">
      {#each filters as filter, i}
        <button
          type="button"
          role="tab"
          aria-selected={active === i}
          onclick={() => (active = i)}
          class="rounded-full px-3.5 py-[7px] text-[13px] font-medium {active === i ? 'bg-primary text-white' : 'border border-border bg-surface text-text-secondary'}"
        >
          {filter.label}
        </button>
      {/each}
    </div>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if history === null}
      <p class="text-[13px] text-text-secondary">Memuat riwayat…</p>
    {:else if shown.length === 0}
      <p class="rounded-[14px] border border-border bg-background p-3.5 text-[13px] text-text-secondary">Belum ada riwayat presensi.</p>
    {:else}
      {#each shown as a (a.id)}
        <div class="flex items-center gap-3 rounded-[14px] border border-border bg-background p-3.5">
          <span class="flex size-10 shrink-0 items-center justify-center rounded-full text-[16.8px] font-semibold {STATUS_TONE[a.status]}">
            {new Date(a.attendance_date).getDate()}
          </span>
          <span class="flex min-w-0 flex-1 flex-col gap-0.5">
            <span class="truncate text-[13px] font-semibold">{a.subject ?? "Mata pelajaran"}</span>
            <span class="text-[11px] text-text-secondary">{date(a.attendance_date)}</span>
          </span>
          <span class="rounded-[10px] px-2.5 py-1 text-[11px] font-semibold {STATUS_TONE[a.status]}">{STATUS_LABEL[a.status]}</span>
        </div>
      {/each}
    {/if}
  </main>
</div>
