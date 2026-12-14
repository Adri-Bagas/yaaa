<script lang="ts">
  import { page } from "$app/state";
  import { admin, type StudyGroupDetail } from "$lib/admin";
  import AttendanceCard from "$lib/admin/AttendanceCard.svelte";
  import ProfileFields from "$lib/admin/ProfileFields.svelte";
  import ScheduleList from "$lib/admin/ScheduleList.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty } from "$lib/ui/form";

  let profile = $state<StudyGroupDetail | null>(null);
  let error = $state("");

  $effect(() => {
    admin
      .get<StudyGroupDetail>(`/study-groups/${page.params.id}`)
      .then((p) => (profile = p))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head>
  <title>{profile?.group.name ?? "Detail kelas"} · HadirKu TU</title>
</svelte:head>

<div class="space-y-5">
  <a href="/admin/kelas" class="inline-flex items-center gap-1.5 text-sm font-semibold text-action">
    <Icon name="back" size={16} />
    <span>Kembali ke daftar kelas</span>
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
      <h2 class="text-2xl font-bold tracking-tight text-ink">Kelas {profile.group.name}</h2>
      <p class="mt-1 text-sm text-ink-2">
        Tingkat {profile.group.grade_level}
        {#if profile.group.academic_year}· Tahun ajaran {profile.group.academic_year}{/if}
        · {profile.group.students} siswa
      </p>
    </header>

    <div class="grid gap-4 lg:grid-cols-[minmax(0,1.4fr)_minmax(0,1fr)]">
      <div class="space-y-4">
        <ProfileFields
          title="Data kelas"
          rows={[
            { label: "Nama kelas", value: profile.group.name },
            { label: "Tingkat", value: profile.group.grade_level },
            { label: "Tahun ajaran", value: profile.group.academic_year },
            { label: "Wali kelas", value: profile.group.homeroom_teacher ?? "Belum ada wali kelas" },
            { label: "Jumlah siswa", value: profile.group.students },
          ]}
        />

        <section class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
          <div class="border-b border-rule px-5 py-4">
            <h3 class="text-base font-bold text-ink">Siswa & kehadiran</h3>
            <p class="mt-0.5 text-sm text-ink-2">Kehadiran tiap siswa pada pelajaran kelas ini</p>
          </div>
          {#if profile.students.length === 0}
            <p class={empty}>Belum ada siswa di kelas ini.</p>
          {:else}
            <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
            <div tabindex="0" role="region" aria-label="Siswa kelas" class="overflow-x-auto">
              <table class="w-full border-collapse text-left text-sm">
                <thead>
                  <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                    <th scope="col" class="px-5 py-3.5">Siswa</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Pertemuan</th>
                    <th scope="col" class="px-5 py-3.5 text-right">Kehadiran</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-rule">
                  {#each profile.students as student (student.id)}
                    <tr class="transition-colors hover:bg-sunken/40">
                      <td class="px-5 py-3.5">
                        <a href={`/admin/siswa/${student.id}`} class="font-semibold text-action hover:underline">
                          {student.name}
                        </a>
                        <p class="text-xs text-ink-3">NIS {student.nis}</p>
                      </td>
                      <td class="px-5 py-3.5 text-right text-ink-2">{student.attendance.total}</td>
                      <td class="px-5 py-3.5 text-right">
                        <span
                          class="font-semibold {student.attendance.percent === null
                            ? 'text-ink-3'
                            : student.under_threshold
                              ? 'text-absent-ink'
                              : 'text-present-ink'}"
                        >
                          {student.attendance.percent ?? "—"}%
                        </span>
                        {#if student.under_threshold}
                          <span class="ml-1.5 rounded-[var(--radius-chip)] bg-absent-soft px-1.5 py-0.5 text-[11px] font-semibold text-absent-ink">
                            Di bawah {profile.attendance.threshold}%
                          </span>
                        {/if}
                      </td>
                    </tr>
                  {/each}
                </tbody>
              </table>
            </div>
          {/if}
        </section>
      </div>

      <div class="space-y-4">
        <AttendanceCard
          title="Kehadiran kelas"
          hint={profile.group.academic_year ? `Tahun ajaran ${profile.group.academic_year}` : "Tahun ajaran aktif"}
          tally={profile.attendance.overall}
          threshold={profile.attendance.threshold}
          subjects={profile.attendance.subjects}
        />
        <ScheduleList schedules={profile.schedules} variant="student" />
      </div>
    </div>
  {/if}
</div>
