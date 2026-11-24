<script lang="ts">
  import { goto } from "$app/navigation";
  import { page } from "$app/state";
  import { api } from "$lib/api";
  import { WINDOW_LABEL } from "$lib/attendance";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { isoDay, type Lesson, type Roster as RosterType } from "$lib/teacher";
  import Roster from "$lib/teacher/Roster.svelte";
  import { teacherNav } from "$lib/teacher/nav";
  import { hhmm } from "$lib/time";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import Icon from "$lib/ui/Icon.svelte";

  const nav = teacherNav();
  const id = $derived(Number(page.params.id));
  const date = $derived(page.url.searchParams.get("tanggal") ?? isoDay(new Date()));
  let lesson = $state<Lesson | null>(null);
  let today = $state(isoDay(new Date()));

  // The band needs the lesson's name; the roster below loads the same data and keeps it live
  $effect(() => {
    if (!requireRole("teacher")) return;
    api<RosterType>(`/teacher/schedules/${id}/roster?date=${date}`)
      .then((r) => {
        lesson = r.lesson;
        today = r.now.slice(0, 10);
      })
      .catch((e) => handleError(e, () => {}));
  });

  // Lessons repeat weekly, so the previous and next meeting are seven days away
  const shift = (days: number) => {
    const d = new Date(date);
    d.setDate(d.getDate() + days);
    return isoDay(d);
  };
  const dayLabel = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { weekday: "long", day: "numeric", month: "short" });
</script>

<svelte:head><title>{lesson ? `${lesson.subject} ${lesson.study_group}` : "Daftar siswa"} · HadirKu Guru</title></svelte:head>

<AppHeader
  back
  {nav}
  title={lesson ? `${lesson.subject} · ${lesson.study_group}` : "Daftar siswa"}
  sub={lesson ? `${dayLabel(date)} · ${lesson.period ? `jam ke-${lesson.period} · ` : ""}${hhmm(lesson.start_time)}–${hhmm(lesson.end_time)} · ${WINDOW_LABEL[lesson.window]}` : dayLabel(date)}
>
  <div class="flex items-center justify-between gap-2">
    <button type="button" onclick={() => goto(`?tanggal=${shift(-7)}`, { replaceState: true })} class="-ml-3 inline-flex h-11 items-center gap-1 rounded-[var(--radius-control)] px-3 text-sm font-semibold text-band-ink hover:bg-white/10">
      <Icon name="back" size={18} />Pertemuan sebelumnya
    </button>
    {#if shift(7) <= today}
      <button type="button" onclick={() => goto(`?tanggal=${shift(7)}`, { replaceState: true })} class="-mr-3 inline-flex h-11 items-center gap-1 rounded-[var(--radius-control)] px-3 text-sm font-semibold text-band-ink hover:bg-white/10">
        Berikutnya<Icon name="next" size={18} />
      </button>
    {/if}
  </div>
</AppHeader>

<main class="mx-auto max-w-[430px] pb-24 lg:max-w-[960px] lg:px-8 lg:pb-12">
  {#key `${id}-${date}`}
    <Roster scheduleId={id} {date} />
  {/key}
</main>

<AppNav items={nav} />
