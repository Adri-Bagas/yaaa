<script lang="ts">
  import { page } from "$app/state";
  import { WEEKDAYS, admin, type SubjectDetail } from "$lib/admin";
  import AttendanceCard from "$lib/admin/AttendanceCard.svelte";
  import ProfileFields from "$lib/admin/ProfileFields.svelte";
  import { handleError } from "$lib/auth";
  import { hhmm, subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty } from "$lib/ui/form";

  let profile = $state<SubjectDetail | null>(null);
  let error = $state("");

  $effect(() => {
    admin
      .get<SubjectDetail>(`/subjects/${page.params.id}`)
      .then((p) => (profile = p))
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  const dayLabel = (value: number) => WEEKDAYS.find((day) => day.value === value)?.label ?? "—";
</script>

<svelte:head>
  <title>{profile?.subject.name ?? "Detail mata pelajaran"} · HadirKu TU</title>
</svelte:head>

<div class="space-y-5">
  <a href="/admin/mapel" class="inline-flex items-center gap-1.5 text-sm font-semibold text-action">
    <Icon name="back" size={16} />
    <span>Kembali ke daftar mata pelajaran</span>
  </a>

  {#if error}
    <p role="alert" class={alert}>{error}</p>
  {:else if profile === null}
    <div class="h-28 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
    <div class="grid gap-4 lg:grid-cols-2">
      <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
      <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
    </div>
  {:else}
    <header>
      <h2 class="flex items-center gap-2.5 text-2xl font-bold tracking-tight text-ink">
        <span class="size-3.5 shrink-0 rounded-[3px]" style="background: {subjectTone(profile.subject.name)}"></span>
        <span>{profile.subject.name}</span>
      </h2>
      <p class="mt-1 text-sm text-ink-2">
        Tingkat {profile.subject.grade_level} · {profile.classes.length} kelas · {profile.teachers.length} guru
      </p>
    </header>

    <div class="grid gap-4 lg:grid-cols-2">
      <ProfileFields
        title="Data mata pelajaran"
        rows={[
          { label: "Nama", value: profile.subject.name },
          { label: "Tingkat", value: profile.subject.grade_level },
          { label: "Kelas", value: profile.classes.length },
          { label: "Guru pengajar", value: profile.teachers.join(", ") || "Belum ada guru" },
        ]}
      />
      <AttendanceCard
        title="Kehadiran mata pelajaran"
        hint="Seluruh kelas yang mempelajari mapel ini"
        tally={profile.attendance.overall}
        threshold={profile.attendance.threshold}
      />
    </div>

    <section class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
      <div class="border-b border-rule px-5 py-4">
        <h3 class="text-base font-bold text-ink">Kelas & kehadiran</h3>
      </div>
      {#if profile.classes.length === 0}
        <p class={empty}>Belum ada kelas yang mempelajari mapel ini.</p>
      {:else}
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Kelas mata pelajaran" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Kelas</th>
                <th scope="col" class="px-5 py-3.5">Guru</th>
                <th scope="col" class="px-5 py-3.5 text-right">Siswa</th>
                <th scope="col" class="px-5 py-3.5 text-right">Pertemuan</th>
                <th scope="col" class="px-5 py-3.5 text-right">Kehadiran</th>
                <th scope="col" class="px-5 py-3.5 text-right">Di bawah {profile.attendance.threshold}%</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each profile.classes as group (group.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5">
                    <a href={`/admin/kelas/${group.id}`} class="font-semibold text-action hover:underline">{group.name}</a>
                    <p class="text-xs text-ink-3">{group.academic_year ?? "—"}</p>
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">{group.teachers.join(", ") || "—"}</td>
                  <td class="px-5 py-3.5 text-right text-ink-2">{group.students}</td>
                  <td class="px-5 py-3.5 text-right text-ink-2">{group.attendance.total}</td>
                  <td class="px-5 py-3.5 text-right font-semibold {group.attendance.percent === null
                    ? 'text-ink-3'
                    : group.attendance.percent < profile.attendance.threshold
                      ? 'text-absent-ink'
                      : 'text-present-ink'}">
                    {group.attendance.percent ?? "—"}%
                  </td>
                  <td class="px-5 py-3.5 text-right {group.under_threshold_students > 0 ? 'font-semibold text-absent-ink' : 'text-ink-2'}">
                    {group.under_threshold_students}
                  </td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      {/if}
    </section>

    <section class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
      <div class="border-b border-rule px-5 py-4">
        <h3 class="text-base font-bold text-ink">Jadwal mengajar</h3>
      </div>
      {#if profile.schedules.length === 0}
        <p class={empty}>Belum ada jadwal untuk mapel ini.</p>
      {:else}
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Jadwal mata pelajaran" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Hari</th>
                <th scope="col" class="px-5 py-3.5">Jam</th>
                <th scope="col" class="px-5 py-3.5">Kelas</th>
                <th scope="col" class="px-5 py-3.5">Guru</th>
                <th scope="col" class="px-5 py-3.5">Ruang</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each profile.schedules as lesson (lesson.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5 font-semibold text-ink">{dayLabel(lesson.day_of_week)}</td>
                  <td class="px-5 py-3.5 font-mono text-[13px] text-ink-2">
                    {hhmm(lesson.start_time)}–{hhmm(lesson.end_time)}
                  </td>
                  <td class="px-5 py-3.5">
                    <a href={`/admin/kelas/${lesson.study_group_id}`} class="font-semibold text-action hover:underline">
                      {lesson.study_group}
                    </a>
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">{lesson.teacher}</td>
                  <td class="px-5 py-3.5 text-ink-2">{lesson.room}</td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      {/if}
    </section>
  {/if}
</div>
