<script lang="ts">
  import { admin, type SchoolAttendance, type StudyGroup, type Subject } from "$lib/admin";
  import AttendanceCard from "$lib/admin/AttendanceCard.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field } from "$lib/ui/form";

  let groups = $state<StudyGroup[]>([]);
  let subjects = $state<Subject[]>([]);
  let groupId = $state("");
  let subjectId = $state("");
  let recap = $state<SchoolAttendance | null>(null);
  let error = $state("");
  let loading = $state(true);

  $effect(() => {
    Promise.all([admin.get<StudyGroup[]>("/study-groups"), admin.get<Subject[]>("/subjects")])
      .then(([g, s]) => {
        groups = g;
        subjects = s;
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  $effect(() => {
    const group = groupId;
    const subject = subjectId;
    const params = new URLSearchParams();
    if (group) params.set("study_group_id", group);
    if (subject) params.set("subject_id", subject);
    const query = params.toString();

    loading = true;
    error = "";
    admin
      .get<SchoolAttendance>(`/attendance-recap${query ? `?${query}` : ""}`)
      .then((r) => (recap = r))
      .catch((e) => {
        recap = null;
        handleError(e, (m) => (error = m));
      })
      .finally(() => (loading = false));
  });

  const hint = $derived(
    recap ? `Tahun ajaran ${recap.academic_year.year} · ${recap.students.total} siswa` : "Tahun ajaran aktif",
  );

  const tone = (percent: number | null) =>
    percent === null ? "text-ink-3" : percent < (recap?.threshold ?? 75) ? "text-absent-ink" : "text-present-ink";
</script>

<Section title="Kehadiran sekolah" {hint}>
  {#snippet tools()}
    <select bind:value={groupId} aria-label="Filter kelas" class="{field} h-11 w-full sm:w-44">
      <option value="">Semua kelas</option>
      {#each groups as group (group.id)}
        <option value={String(group.id)}>{group.name}</option>
      {/each}
    </select>
    <select bind:value={subjectId} aria-label="Filter mata pelajaran" class="{field} h-11 w-full sm:w-44">
      <option value="">Semua mapel</option>
      {#each subjects as subject (subject.id)}
        <option value={String(subject.id)}>{subject.name}</option>
      {/each}
    </select>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}

    {#if loading && recap === null}
      <div class="space-y-4">
        <div class="h-52 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
        <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
      </div>
    {:else if recap}
      <div class="space-y-5">
        <div class="grid gap-4 lg:grid-cols-[minmax(0,2fr)_minmax(0,1fr)]">
          <AttendanceCard
            title="Kehadiran keseluruhan"
            hint={groupId || subjectId ? "Sesuai filter yang dipilih" : "Seluruh kelas pada tahun ajaran aktif"}
            tally={recap.overall}
            threshold={recap.threshold}
          />
          <section class="rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
            <h3 class="text-base font-bold text-ink">Siswa</h3>
            <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{recap.students.total}</p>
            <p class="mt-1 text-sm text-ink-2">siswa punya catatan kehadiran</p>
            <p class="mt-4 text-sm">
              <span class="font-semibold {recap.students.under_threshold > 0 ? 'text-absent-ink' : 'text-present-ink'}">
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
                        <p class="font-semibold text-ink">{group.name}</p>
                        <p class="text-xs text-ink-3">Tingkat {group.grade_level}</p>
                      </td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{group.students}</td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{group.attendance.total}</td>
                      <td class="px-5 py-3.5 text-right font-semibold {tone(group.attendance.percent)}">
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
                      <td class="px-5 py-3.5 text-right font-semibold {tone(subject.attendance.percent)}">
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
  {/snippet}
</Section>
