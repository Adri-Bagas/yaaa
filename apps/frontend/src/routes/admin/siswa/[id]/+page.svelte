<script lang="ts">
  import { page } from "$app/state";
  import { admin, type StudentProfile } from "$lib/admin";
  import AccountCard from "$lib/admin/AccountCard.svelte";
  import AttendanceCard from "$lib/admin/AttendanceCard.svelte";
  import ProfileFields from "$lib/admin/ProfileFields.svelte";
  import ScheduleList from "$lib/admin/ScheduleList.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert } from "$lib/ui/form";

  let profile = $state<StudentProfile | null>(null);
  let error = $state("");

  $effect(() => {
    admin
      .get<StudentProfile>(`/students/${page.params.id}`)
      .then((p) => (profile = p))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head>
  <title>{profile?.student.name ?? "Profil siswa"} · HadirKu TU</title>
</svelte:head>

<div class="space-y-5">
  <a href="/admin/siswa" class="inline-flex items-center gap-1.5 text-sm font-semibold text-action">
    <Icon name="back" size={16} />
    <span>Kembali ke daftar siswa</span>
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
      <h2 class="text-2xl font-bold tracking-tight text-ink">{profile.student.name}</h2>
      <p class="mt-1 text-sm text-ink-2">
        NIS {profile.student.nis}
        {#if profile.student.study_group}· Kelas {profile.student.study_group}{/if}
      </p>
    </header>

    <div class="grid gap-4 lg:grid-cols-2">
      <div class="space-y-4">
        <AccountCard account={profile.account} />
        <ProfileFields
          title="Data siswa"
          rows={[
            { label: "Nama lengkap", value: profile.student.name },
            { label: "NIS", value: profile.student.nis },
            { label: "NISN", value: profile.student.nisn },
            { label: "Angkatan", value: profile.student.cohort_year },
          ]}
        />
        <ProfileFields
          title="Kelas saat ini"
          rows={
            profile.class
              ? [
                  { label: "Kelas", value: profile.class.name },
                  { label: "Tingkat", value: profile.class.grade_level },
                  { label: "Tahun ajaran", value: profile.class.academic_year },
                  { label: "Wali kelas", value: profile.class.homeroom_teacher },
                  { label: "Jumlah siswa", value: profile.class.students },
                  { label: "Status", value: profile.class.status },
                ]
              : [{ label: "Kelas", value: "Belum terdaftar di kelas" }]
          }
        />
      </div>

      <div class="space-y-4">
        <AttendanceCard
          title="Kehadiran tahun ini"
          hint="Pelajaran kelas saat ini"
          tally={profile.attendance.overall}
          threshold={profile.attendance.threshold}
          subjects={profile.attendance.subjects}
        />
        <ScheduleList schedules={profile.schedules} variant="student" />
        <section class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
          <div class="border-b border-rule px-5 py-4">
            <h3 class="text-base font-bold text-ink">Riwayat kelas</h3>
          </div>
          {#if profile.enrollments.length === 0}
            <p class="p-5 text-sm text-ink-2">Belum ada riwayat kelas.</p>
          {:else}
            <ul class="divide-y divide-rule">
              {#each profile.enrollments as enrollment (enrollment.id)}
                <li class="flex items-center justify-between gap-3 px-5 py-3 text-sm">
                  <span class="min-w-0">
                    <span class="font-semibold text-ink">{enrollment.study_group ?? "Tanpa kelas"}</span>
                    <span class="block text-[13px] text-ink-3">{enrollment.academic_year ?? "—"}</span>
                  </span>
                  <span
                    class="shrink-0 rounded-[var(--radius-chip)] px-2.5 py-0.5 text-xs font-semibold {enrollment.status ===
                    'active'
                      ? 'bg-action-soft text-action'
                      : 'bg-sunken text-ink-3'}"
                  >
                    {enrollment.status}
                  </span>
                </li>
              {/each}
            </ul>
          {/if}
        </section>
      </div>
    </div>
  {/if}
</div>
