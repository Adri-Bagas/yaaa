<script lang="ts">
  import { WEEKDAYS, type AdminSchedule } from "$lib/admin";
  import { hhmm, subjectTone } from "$lib/time";

  // Weekly schedule for one person. A student row names the teacher; a teacher
  // row names the class they teach in that slot.
  let { schedules, variant }: { schedules: AdminSchedule[]; variant: "student" | "teacher" } = $props();

  const days = $derived(
    WEEKDAYS.map((day) => ({
      ...day,
      lessons: schedules
        .filter((lesson) => lesson.day_of_week === day.value)
        .sort((a, b) => a.start_time.localeCompare(b.start_time)),
    })).filter((day) => day.lessons.length > 0),
  );
</script>

<section class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
  <div class="border-b border-rule px-5 py-4">
    <h3 class="text-base font-bold text-ink">Jadwal mingguan</h3>
    <p class="mt-0.5 text-sm text-ink-2">
      {variant === "student" ? "Pelajaran kelas saat ini" : "Pelajaran yang diajar"}
    </p>
  </div>

  {#if days.length === 0}
    <p class="p-5 text-sm text-ink-2">Belum ada jadwal.</p>
  {:else}
    <div class="divide-y divide-rule">
      {#each days as day (day.value)}
        <div class="px-5 py-3.5">
          <h4 class="text-xs font-semibold tracking-wide text-ink-3 uppercase">{day.label}</h4>
          <ul class="mt-2 space-y-2">
            {#each day.lessons as lesson (lesson.id)}
              <li class="flex items-start gap-3 rounded-[var(--radius-control)] bg-sunken/60 px-3 py-2.5">
                <span class="w-16 shrink-0 font-mono text-[13px] font-semibold text-ink-2">
                  {hhmm(lesson.start_time)}–{hhmm(lesson.end_time)}
                </span>
                <span class="min-w-0">
                  <span class="flex items-start gap-1.5 text-sm font-semibold text-ink">
                    <span class="mt-1.5 size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(lesson.subject)}"></span>
                    <span class="break-words">{lesson.subject}</span>
                  </span>
                  <span class="mt-0.5 block truncate text-[13px] text-ink-2">
                    {variant === "student" ? lesson.teacher : lesson.study_group}
                  </span>
                  <span class="block truncate text-[12px] text-ink-3">{lesson.room}</span>
                </span>
              </li>
            {/each}
          </ul>
        </div>
      {/each}
    </div>
  {/if}
</section>
