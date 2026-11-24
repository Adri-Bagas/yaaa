<script lang="ts">
  import { clock, minutesNow, minutesOf } from "$lib/time";

  // Garis Jendela: the lesson's check-in window drawn on its own time line.
  // Solid = on time, hatched = late, dotted = closed, red needle = now.
  let {
    start,
    end,
    now,
    filled = false,
    size = "sm",
  }: { start: string; end: string; now: Date; filled?: boolean; size?: "sm" | "lg" } = $props();

  const fmt = (m: number) => clock(new Date(2000, 0, 1, Math.floor(m / 60), m % 60));

  const t = $derived(minutesOf(start));
  const e = $derived(minutesOf(end));
  const from = $derived(t - 10);
  const to = $derived(e + 10);
  const span = $derived(to - from);
  const closedFrom = $derived(Math.min(t + 15, e));
  const pct = (m: number) => ((m - from) / span) * 100;

  const segments = $derived([
    { kind: "ok", from, to: t },
    { kind: "late", from: t, to: closedFrom },
    { kind: "closed", from: closedFrom, to: e },
    { kind: "late", from: e, to },
  ]);
  const nowMin = $derived(minutesNow(now));
  const needle = $derived(nowMin >= from && nowMin <= to ? pct(nowMin) : null);
  const ticks = $derived(size === "lg" ? [from, t, closedFrom, e, to] : [t, e]);

  const summary = $derived(
    `Jendela absen: tepat waktu ${fmt(from)} sampai ${fmt(t)}, terlambat sampai ${fmt(closedFrom)}, ditutup sampai ${fmt(e)}, terlambat lagi sampai ${fmt(to)}`,
  );
</script>

<div role="img" aria-label={summary} class="w-full">
  <div class="relative {size === 'lg' ? 'h-5' : 'h-3'} overflow-visible">
    <div class="absolute inset-0 flex overflow-hidden rounded-[3px] border border-rule bg-raised">
      {#each segments as s, i (i)}
        <span
          class="h-full {s.kind === 'ok' ? 'bg-present' : s.kind === 'late' ? 'hatch-late' : 'dots-closed'}"
          style="width: {((s.to - s.from) / span) * 100}%"
        ></span>
      {/each}
    </div>
    <span
      class="absolute inset-0 origin-left rounded-[3px] bg-present transition-transform duration-200 ease-[var(--ease-out)]"
      style="transform: scaleX({filled ? 1 : 0})"
    ></span>
    {#if needle !== null && !filled}
      <span class="absolute -top-1 -bottom-1 w-[2px] -translate-x-1/2 rounded-full bg-now" style="left: {needle}%"></span>
    {/if}
  </div>
  <div class="relative mt-1.5 h-4 text-[12px] text-ink-3">
    {#each ticks as m, i (i)}
      <span
        class="absolute {i === 0 ? '' : i === ticks.length - 1 ? '-translate-x-full' : '-translate-x-1/2'}"
        style="left: {pct(m)}%">{fmt(m)}</span
      >
    {/each}
  </div>
</div>
