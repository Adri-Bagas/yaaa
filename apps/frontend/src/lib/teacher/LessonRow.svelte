<script lang="ts">
  import { WINDOW_LABEL } from "$lib/attendance";
  import type { Lesson } from "$lib/teacher";
  import { hhmm, subjectTone } from "$lib/time";
  import Counts from "./Counts.svelte";
  import WindowStrip from "$lib/ui/WindowStrip.svelte";

  // A teacher's timetable row: same grid as the student row, counts under the meta line
  let {
    lesson,
    now,
    href,
    selected = false,
    onselect,
  }: { lesson: Lesson; now: Date; href: string; selected?: boolean; onselect?: (e: MouseEvent) => void } = $props();

  const open = $derived(lesson.window === "open");
</script>

<li class="relative grid grid-cols-[68px_1fr] border-b border-rule {open || selected ? 'bg-raised' : ''}">
  {#if selected}<span aria-hidden="true" class="absolute inset-y-0 left-0 hidden w-[3px] bg-action lg:block"></span>{/if}
  <div class="pt-4 pl-5 text-sm font-bold">
    {#if lesson.period}<span class="block text-[12px] font-semibold text-ink-3">ke-{lesson.period}</span>{/if}
    {hhmm(lesson.start_time)}<span class="block font-normal text-ink-3">{hhmm(lesson.end_time)}</span>
  </div>
  <div class="min-w-0 border-l border-rule py-4 pr-5 pl-3">
    <a {href} onclick={onselect} aria-current={selected ? "true" : undefined} class="group block">
      <p class="flex items-center gap-2 font-bold">
        <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(lesson.subject)}"></span>
        <span class="truncate group-hover:underline group-hover:underline-offset-4">{lesson.subject}</span>
      </p>
      <p class="mt-1 truncate text-sm text-ink-2">
        <span class="font-semibold text-ink">{lesson.study_group}</span>{lesson.room ? ` · ${lesson.room}` : ""} · {WINDOW_LABEL[lesson.window]}
      </p>
      {#if lesson.window !== "upcoming"}
        <div class="mt-2"><Counts counts={lesson.counts} over={lesson.window === "over"} /></div>
      {:else}
        <p class="mt-1 text-[13px] text-ink-3">{lesson.counts.total} siswa</p>
      {/if}
    </a>
    {#if open}
      <div class="mt-4"><WindowStrip start={lesson.start_time} end={lesson.end_time} {now} /></div>
    {/if}
  </div>
</li>
