<script lang="ts">
  import { page } from "$app/state";
  import { admin, type TeacherProfile } from "$lib/admin";
  import AccountCard from "$lib/admin/AccountCard.svelte";
  import ProfileFields from "$lib/admin/ProfileFields.svelte";
  import ScheduleList from "$lib/admin/ScheduleList.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert } from "$lib/ui/form";

  let profile = $state<TeacherProfile | null>(null);
  let error = $state("");

  $effect(() => {
    admin
      .get<TeacherProfile>(`/teachers/${page.params.id}`)
      .then((p) => (profile = p))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head>
  <title>{profile?.teacher.name ?? "Profil guru"} · HadirKu TU</title>
</svelte:head>

<div class="space-y-5">
  <a href="/admin/guru" class="inline-flex items-center gap-1.5 text-sm font-semibold text-action">
    <Icon name="back" size={16} />
    <span>Kembali ke daftar guru</span>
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
      <h2 class="text-2xl font-bold tracking-tight text-ink">{profile.teacher.name}</h2>
      <p class="mt-1 text-sm text-ink-2">
        NIP {profile.teacher.employee_number} · {profile.teacher.lessons} jadwal mengajar
      </p>
    </header>

    <div class="grid gap-4 lg:grid-cols-2">
      <div class="space-y-4">
        <AccountCard account={profile.account} />
        <ProfileFields
          title="Data guru"
          rows={[
            { label: "Nama lengkap", value: profile.teacher.name },
            { label: "Nomor pegawai", value: profile.teacher.employee_number },
            { label: "Email", value: profile.teacher.email },
            { label: "Jadwal mengajar", value: profile.teacher.lessons },
            { label: "Wali kelas", value: profile.teacher.homeroom_of.join(", ") || "—" },
          ]}
        />
      </div>

      <div class="space-y-4">
        <ScheduleList schedules={profile.schedules} variant="teacher" />
        <section class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
          <div class="border-b border-rule px-5 py-4">
            <h3 class="text-base font-bold text-ink">Kelas</h3>
            <p class="mt-0.5 text-sm text-ink-2">Kelas yang diajar atau menjadi wali kelas</p>
          </div>
          {#if profile.classes.length === 0}
            <p class="p-5 text-sm text-ink-2">Belum ada kelas.</p>
          {:else}
            <ul class="divide-y divide-rule">
              {#each profile.classes as group (group.id)}
                <li class="px-5 py-3 text-sm">
                  <div class="flex items-center justify-between gap-3">
                    <span class="font-semibold text-ink">{group.name}</span>
                    <span class="text-[13px] text-ink-3">{group.students} siswa</span>
                  </div>
                  <p class="mt-0.5 text-[13px] text-ink-2">
                    {group.academic_year ?? "—"} · Wali {group.homeroom_teacher ?? "—"}
                  </p>
                  {#if group.attendance}
                    <p class="mt-1 flex flex-wrap items-center gap-x-1.5 text-[13px]">
                      <span
                        class="font-semibold {group.attendance.percent === null
                          ? 'text-ink-3'
                          : group.attendance.percent < 75
                            ? 'text-absent-ink'
                            : 'text-present-ink'}"
                      >
                        {group.attendance.percent ?? "—"}% kehadiran
                      </span>
                      <span class="text-ink-3">· {group.attendance.total} pertemuan</span>
                      {#if (group.under_threshold_students ?? 0) > 0}
                        <span class="text-late-ink">· {group.under_threshold_students} siswa di bawah 75%</span>
                      {/if}
                    </p>
                  {/if}
                  {#if group.homeroom}
                    <span class="mt-1.5 inline-flex rounded-[var(--radius-chip)] bg-action-soft px-2.5 py-0.5 text-xs font-semibold text-action">
                      Wali kelas
                    </span>
                  {/if}
                </li>
              {/each}
            </ul>
          {/if}
        </section>
      </div>
    </div>
  {/if}
</div>
