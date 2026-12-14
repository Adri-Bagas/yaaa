<script lang="ts">
  import type { AttendanceTally, SubjectTally } from "$lib/admin";

  // One attendance summary: headline percentage, status counts, optional
  // per-subject rows. Present + late count as attended, matching the backend.
  let {
    tally,
    threshold = 75,
    subjects = [],
    title = "Kehadiran",
    hint = "",
  }: {
    tally: AttendanceTally;
    threshold?: number;
    subjects?: SubjectTally[];
    title?: string;
    hint?: string;
  } = $props();

  const percent = $derived(tally.percent);
  const below = $derived(percent !== null && percent < threshold);

  const counts = $derived([
    { label: "Hadir", value: tally.present },
    { label: "Terlambat", value: tally.late },
    { label: "Izin", value: tally.excused },
    { label: "Sakit", value: tally.sick },
    { label: "Alpa", value: tally.absent },
  ]);
</script>

<section class="rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
  <div class="flex items-start justify-between gap-4">
    <div class="min-w-0">
      <h3 class="text-base font-bold text-ink">{title}</h3>
      {#if hint}<p class="mt-0.5 text-sm text-ink-2">{hint}</p>{/if}
    </div>
    <p
      class="shrink-0 rounded-[var(--radius-control)] px-3 py-1.5 text-xl font-bold {percent === null
        ? 'bg-sunken text-ink-3'
        : below
          ? 'bg-absent-soft text-absent-ink'
          : 'bg-present-soft text-present-ink'}"
    >
      {percent ?? "—"}<span class="text-sm font-semibold">%</span>
    </p>
  </div>

  <div
    role="progressbar"
    aria-label="Persentase kehadiran"
    aria-valuemin="0"
    aria-valuemax="100"
    aria-valuenow={percent ?? 0}
    class="mt-4 h-2 overflow-hidden rounded-full bg-sunken"
  >
    <div
      class="h-full rounded-full {below ? 'bg-absent' : 'bg-present'}"
      style="width: {percent ?? 0}%"
    ></div>
  </div>

  <dl class="mt-4 grid grid-cols-5 gap-1.5 text-center">
    {#each counts as count (count.label)}
      <div class="rounded-[var(--radius-control)] bg-sunken/70 px-1 py-2">
        <dt class="text-[11px] font-semibold text-ink-3">{count.label}</dt>
        <dd class="mt-0.5 text-sm font-bold text-ink">{count.value}</dd>
      </div>
    {/each}
  </dl>

  <p class="mt-3 text-[12px] text-ink-3">
    {tally.total} pertemuan tercatat · ambang aman {threshold}%
  </p>

  {#if subjects.length > 0}
    <ul class="mt-3 divide-y divide-rule border-t border-rule">
      {#each subjects as subject (subject.id)}
        <li class="flex items-center justify-between gap-3 py-2.5 text-sm">
          <span class="min-w-0 truncate text-ink-2">{subject.name ?? "Mata pelajaran"}</span>
          <span class="shrink-0 font-semibold {subject.tally.percent === null ? 'text-ink-3' : subject.tally.percent < threshold ? 'text-absent-ink' : 'text-ink'}">
            {subject.tally.percent ?? "—"}%
            <span class="font-normal text-ink-3">({subject.tally.total})</span>
          </span>
        </li>
      {/each}
    </ul>
  {/if}
</section>
