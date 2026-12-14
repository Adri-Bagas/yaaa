<script lang="ts">
  import { api } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import AttendanceCard from "$lib/admin/AttendanceCard.svelte";
  import type { TeacherRecap } from "$lib/teacher";
  import { teacherNav } from "$lib/teacher/nav";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import { alert, empty, field } from "$lib/ui/form";

  const nav = teacherNav();

  let groupId = $state("");
  let subjectId = $state("");
  let recap = $state<TeacherRecap | null>(null);
  let error = $state("");
  let loading = $state(true);

  $effect(() => {
    if (!requireRole("teacher")) return;

    const group = groupId;
    const subject = subjectId;
    const params = new URLSearchParams();
    if (group) params.set("study_group_id", group);
    if (subject) params.set("subject_id", subject);
    const query = params.toString();

    loading = true;
    error = "";
    api<TeacherRecap>(`/teacher/attendance-recap${query ? `?${query}` : ""}`)
      .then((r) => (recap = r))
      .catch((e) => {
        recap = null;
        handleError(e, (m) => (error = m));
      })
      .finally(() => (loading = false));
  });

  const hint = $derived(
    recap
      ? `Tahun ajaran ${recap.academic_year.year} · ${recap.students.total} siswa di kelas yang kamu ampu`
      : "Kelas yang kamu ajar dan kelas wali",
  );

  const toned = (percent: number | null) =>
    percent === null
      ? "text-ink-3"
      : percent < (recap?.threshold ?? 75)
        ? "text-absent-ink"
        : "text-present-ink";
</script>

<svelte:head><title>Rekap kehadiran · HadirKu Guru</title></svelte:head>

<AppHeader title="Rekap kehadiran" sub={hint} {nav} />

<main class="mx-auto max-w-[430px] pb-24 lg:max-w-[1280px] lg:px-8 lg:pb-12">
  <div class="flex flex-col gap-2.5 px-5 pt-4 sm:flex-row sm:items-center lg:px-0">
    <select bind:value={groupId} aria-label="Filter kelas" class="{field} sm:w-52">
      <option value="">Semua kelas</option>
      {#each recap?.options.classes ?? [] as option (option.id)}
        <option value={String(option.id)}>{option.name}{option.homeroom ? " (wali)" : ""}</option>
      {/each}
    </select>
    <select bind:value={subjectId} aria-label="Filter mata pelajaran" class="{field} sm:w-52">
      <option value="">Semua mata pelajaran</option>
      {#each recap?.options.subjects ?? [] as option (option.id)}
        <option value={String(option.id)}>{option.name ?? "Mata pelajaran"}</option>
      {/each}
    </select>
  </div>

  <div class="px-5 pt-4 lg:px-0">
    {#if error}
      <p role="alert" class={alert}>{error}</p>
    {:else if loading && recap === null}
      <div class="space-y-4">
        <div class="h-52 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
        <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
      </div>
    {:else if recap}
      <div class="space-y-5">
        <div class="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
          <AttendanceCard
            title="Kehadiran keseluruhan"
            hint={groupId || subjectId ? "Sesuai filter yang dipilih" : "Semua kelas yang kamu ampu"}
            tally={recap.overall}
            threshold={recap.threshold}
          />
          <section class="rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
            <h3 class="text-base font-bold text-ink">Siswa</h3>
            <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{recap.students.total}</p>
            <p class="mt-1 text-sm text-ink-2">siswa punya catatan kehadiran</p>
            <p class="mt-4 text-sm">
              <span
                class="font-semibold {recap.students.under_threshold > 0
                  ? 'text-absent-ink'
                  : 'text-present-ink'}"
              >
                {recap.students.under_threshold}
              </span>
              <span class="text-ink-2"> siswa di bawah {recap.threshold}%</span>
            </p>
          </section>
        </div>

        <section class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
          <div class="border-b border-rule px-5 py-4">
            <h3 class="text-base font-bold text-ink">Per kelas</h3>
          </div>
          {#if recap.classes.length === 0}
            <p class={empty}>Belum ada kelas pada tahun ajaran aktif.</p>
          {:else}
            <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
            <div tabindex="0" role="region" aria-label="Kehadiran per kelas" class="overflow-x-auto">
              <table class="w-full border-collapse text-left text-sm">
                <thead>
                  <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                    <th scope="col" class="px-5 py-3.5">Kelas</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Siswa</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Pertemuan</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Kehadiran</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Di bawah {recap.threshold}%</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-rule">
                  {#each recap.classes as group (group.id)}
                    <tr class="transition-colors hover:bg-sunken/40">
                      <td class="px-5 py-3.5">
                        <p class="flex items-center gap-1.5 font-semibold text-ink">
                          <span>{group.name}</span>
                          {#if group.homeroom}
                            <span class="rounded-[var(--radius-chip)] bg-action-soft px-1.5 py-0.5 text-[11px] font-semibold text-action">
                              Wali
                            </span>
                          {/if}
                        </p>
                        <p class="text-xs text-ink-3">Tingkat {group.grade_level}</p>
                      </td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{group.students}</td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{group.attendance.total}</td>
                      <td class="px-5 py-3.5 text-right font-semibold {toned(group.attendance.percent)}">
                        {group.attendance.percent ?? "—"}%
                      </td>
                      <td
                        class="px-5 py-3.5 text-right {group.under_threshold_students > 0
                          ? 'font-semibold text-absent-ink'
                          : 'text-ink-2'}"
                      >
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
            <h3 class="text-base font-bold text-ink">Per mata pelajaran</h3>
          </div>
          {#if recap.subjects.length === 0}
            <p class={empty}>Belum ada jadwal pelajaran pada tahun ajaran aktif.</p>
          {:else}
            <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
            <div tabindex="0" role="region" aria-label="Kehadiran per mata pelajaran" class="overflow-x-auto">
              <table class="w-full border-collapse text-left text-sm">
                <thead>
                  <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                    <th scope="col" class="px-5 py-3.5">Mata pelajaran</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Pertemuan</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Kehadiran</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-rule">
                  {#each recap.subjects as subject (subject.id)}
                    <tr class="transition-colors hover:bg-sunken/40">
                      <td class="px-5 py-3.5 font-semibold text-ink">{subject.name ?? "Mata pelajaran"}</td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{subject.attendance.total}</td>
                      <td class="px-5 py-3.5 text-right font-semibold {toned(subject.attendance.percent)}">
                        {subject.attendance.percent ?? "—"}%
                      </td>
                    </tr>
                  {/each}
                </tbody>
              </table>
            </div>
          {/if}
        </section>
      </div>
    {/if}
  </div>
</main>

<AppNav items={nav} />
