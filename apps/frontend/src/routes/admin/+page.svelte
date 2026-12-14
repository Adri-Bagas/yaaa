<script lang="ts">
  import {
    ROLE_LABEL,
    admin,
    type AcademicYear,
    type Account,
    type AdminStudent,
    type AdminTeacher,
    type Room,
    type SchoolAttendance,
    type StudyGroup,
    type Subject,
  } from "$lib/admin";
  import { session } from "$lib/api";
  import { handleError } from "$lib/auth";
  import { alert, empty, secondary } from "$lib/ui/form";
  import Icon from "$lib/ui/Icon.svelte";

  let loading = $state(true);
  let error = $state("");

  const isAdmin = $derived(session.user?.roles?.includes("admin") ?? false);

  let years = $state<AcademicYear[]>([]);
  let groups = $state<StudyGroup[]>([]);
  let students = $state<AdminStudent[]>([]);
  let teachers = $state<AdminTeacher[]>([]);
  let subjects = $state<Subject[]>([]);
  let rooms = $state<Room[]>([]);
  let accounts = $state<Account[]>([]);
  let attendance = $state<SchoolAttendance | null>(null);

  async function load() {
    loading = true;
    error = "";
    try {
      const [y, g, s, t, sub, r, acc, recap] = await Promise.all([
        admin.get<AcademicYear[]>("/academic-years"),
        admin.get<StudyGroup[]>("/study-groups"),
        admin.get<AdminStudent[]>("/students"),
        admin.get<AdminTeacher[]>("/teachers"),
        admin.get<Subject[]>("/subjects"),
        admin.get<Room[]>("/rooms"),
        // Staff cannot read accounts; skip the call instead of tripping a 403.
        isAdmin ? admin.get<Account[]>("/accounts") : Promise.resolve([]),
        // A missing active year answers 422; the dashboard still loads without it.
        admin.get<SchoolAttendance>("/attendance-recap").catch(() => null),
      ]);
      years = y;
      groups = g;
      students = s;
      teachers = t;
      subjects = sub;
      rooms = r;
      accounts = acc;
      attendance = recap;
    } catch (err) {
      handleError(err, (m) => (error = m));
    } finally {
      loading = false;
    }
  }

  $effect(() => {
    load();
  });

  const activeYear = $derived(years.find((y) => y.is_active) ?? null);
  const unassignedStudents = $derived(students.filter((s) => !s.study_group_id).length);
  const totalLessons = $derived(teachers.reduce((sum, t) => sum + t.lessons, 0));
  const gpsRooms = $derived(rooms.filter((r) => r.latitude !== null).length);
  const activeAccounts = $derived(accounts.filter((a) => a.is_active).length);

  const recentAccounts = $derived(
    [...accounts]
      .sort((a, b) => {
        if (!a.last_login_at && !b.last_login_at) return b.id - a.id;
        if (!a.last_login_at) return 1;
        if (!b.last_login_at) return -1;
        return b.last_login_at.localeCompare(a.last_login_at);
      })
      .slice(0, 6),
  );

  const quickActions = $derived([
    { href: "/admin/jadwal", label: "Kelola Jadwal", sub: "Atur jam pelajaran", icon: "clock" as const },
    {
      href: "/admin/siswa",
      label: isAdmin ? "Tambah Siswa" : "Data Siswa",
      sub: isAdmin ? "Buat akun & NIS" : "Lihat & ubah profil",
      icon: "users" as const,
    },
    { href: "/admin/kelas", label: "Atur Kelas", sub: "Wali & anggota", icon: "classes" as const },
    ...(isAdmin
      ? [{ href: "/admin/akun", label: "Kelola Akun", sub: "Sandi & status", icon: "shield" as const }]
      : []),
  ]);

  function formatDate(iso: string | null) {
    if (!iso) return "Belum pernah masuk";
    return new Date(iso).toLocaleDateString("id-ID", {
      day: "numeric",
      month: "short",
      year: "numeric",
    });
  }
</script>

<div class="space-y-6">
  <!-- Header / Active Year Banner -->
  <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
    <div>
      <h2 class="text-xl font-bold tracking-tight text-ink sm:text-[22px]">Ringkasan Sekolah</h2>
      <p class="mt-0.5 text-sm text-ink-2">Pantau data akademik, SDM, dan akses cepat tata usaha</p>
    </div>
    {#if !loading && activeYear}
      <a
        href="/admin/tahun-ajaran"
        class="inline-flex min-h-11 items-center gap-2 self-start rounded-[var(--radius-control)] border border-rule bg-raised px-3.5 py-2 text-sm font-semibold text-ink shadow-[var(--shadow-card)] transition-colors hover:bg-sunken"
      >
        <span class="size-2 rounded-full bg-present"></span>
        <span>Tahun Ajaran {activeYear.year}</span>
      </a>
    {:else if !loading && !activeYear && !error}
      <a
        href="/admin/tahun-ajaran"
        class="inline-flex min-h-11 items-center gap-2 self-start rounded-[var(--radius-control)] bg-late-soft px-3.5 py-2 text-sm font-semibold text-late-ink transition-colors hover:opacity-90"
      >
        <Icon name="alert" size={16} />
        <span>Belum ada tahun ajaran aktif</span>
      </a>
    {/if}
  </div>

  {#if error}
    <div role="alert" class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between {alert}">
      <span>{error}</span>
      <button type="button" onclick={load} class="{secondary} h-10 shrink-0 px-3 text-sm">Muat ulang</button>
    </div>
  {/if}

  <!-- KPI / Summary Cards -->
  {#if loading}
    <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4" aria-busy="true" aria-label="Memuat ringkasan">
      {#each [1, 2, 3, 4] as n (n)}
        <div class="h-28 animate-pulse rounded-[var(--radius-card)] border border-rule bg-raised p-5">
          <div class="h-3.5 w-24 rounded bg-sunken"></div>
          <div class="mt-3 h-7 w-16 rounded bg-sunken"></div>
          <div class="mt-2 h-3 w-32 rounded bg-sunken"></div>
        </div>
      {/each}
    </div>
  {:else}
    <div class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
      <a
        href="/admin/kelas"
        class="group rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)] transition-colors hover:border-action/40 hover:bg-raised"
      >
        <div class="flex items-center justify-between text-ink-2">
          <span class="text-xs font-semibold tracking-wide uppercase">Kelas Aktif</span>
          <Icon name="classes" size={18} class="text-action" />
        </div>
        <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{groups.length}</p>
        <p class="mt-1 text-xs text-ink-3">
          {activeYear ? `Periode ${activeYear.year}` : `${years.length} tahun ajaran`}
        </p>
      </a>

      <a
        href="/admin/siswa"
        class="group rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)] transition-colors hover:border-action/40"
      >
        <div class="flex items-center justify-between text-ink-2">
          <span class="text-xs font-semibold tracking-wide uppercase">Total Siswa</span>
          <Icon name="users" size={18} class="text-present-ink" />
        </div>
        <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{students.length}</p>
        <p class="mt-1 text-xs {unassignedStudents > 0 ? 'font-semibold text-late-ink' : 'text-ink-3'}">
          {unassignedStudents > 0 ? `${unassignedStudents} belum masuk kelas` : "Semua sudah masuk kelas"}
        </p>
      </a>

      <a
        href="/admin/guru"
        class="group rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)] transition-colors hover:border-action/40"
      >
        <div class="flex items-center justify-between text-ink-2">
          <span class="text-xs font-semibold tracking-wide uppercase">Total Guru</span>
          <Icon name="teacher" size={18} class="text-leave-ink" />
        </div>
        <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{teachers.length}</p>
        <p class="mt-1 text-xs text-ink-3">{totalLessons} jam mengajar/minggu</p>
      </a>

      <a
        href="/admin/ruang"
        class="group rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)] transition-colors hover:border-action/40"
      >
        <div class="flex items-center justify-between text-ink-2">
          <span class="text-xs font-semibold tracking-wide uppercase">Ruang & Mapel</span>
          <Icon name="room" size={18} class="text-ink-2" />
        </div>
        <p class="mt-2 text-3xl font-bold tracking-tight text-ink">{rooms.length} <span class="text-lg font-semibold text-ink-3">/ {subjects.length}</span></p>
        <p class="mt-1 text-xs text-ink-3">{gpsRooms} ruang pakai cek lokasi</p>
      </a>
    </div>
  {/if}

  <!-- Quick Actions -->
  <section aria-labelledby="quick-actions-heading" class="space-y-3">
    <h3 id="quick-actions-heading" class="text-sm font-bold tracking-wide text-ink-2 uppercase">
      Aksi Cepat
    </h3>
    <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
      {#each quickActions as act (act.href)}
        <a
          href={act.href}
          class="flex min-h-14 items-center gap-3 rounded-[var(--radius-card)] border border-rule bg-raised p-3.5 shadow-[var(--shadow-card)] transition-colors hover:border-action/50 hover:bg-sunken/50"
        >
          <span class="flex size-10 shrink-0 items-center justify-center rounded-[var(--radius-control)] bg-action-soft text-action">
            <Icon name={act.icon} size={18} />
          </span>
          <span class="min-w-0">
            <span class="block truncate text-sm font-bold text-ink">{act.label}</span>
            <span class="block truncate text-xs text-ink-3">{act.sub}</span>
          </span>
        </a>
      {/each}
    </div>
  </section>

  <!-- Overview & Recent Activity -->
  <div class="grid grid-cols-1 gap-6 lg:grid-cols-2">
    <!-- Attendance Overview -->
    <section
      aria-labelledby="attendance-overview-heading"
      class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] overflow-hidden"
    >
      <div class="flex items-center justify-between border-b border-rule px-5 py-3.5">
        <div>
          <h3 id="attendance-overview-heading" class="font-bold text-ink">Kehadiran Sekolah</h3>
          <p class="text-xs text-ink-3">
            {attendance ? `Tahun ajaran ${attendance.academic_year.year}` : "Tahun ajaran aktif"}
          </p>
        </div>
        <a href="/admin/kehadiran" class="inline-flex min-h-10 items-center rounded-[var(--radius-control)] px-2.5 text-sm font-semibold text-action hover:bg-sunken">
          Rekap
        </a>
      </div>

      {#if loading}
        <div class="animate-pulse p-5">
          <div class="h-9 w-24 rounded bg-sunken"></div>
          <div class="mt-4 h-2 rounded-full bg-sunken"></div>
          <div class="mt-4 h-14 rounded bg-sunken"></div>
        </div>
      {:else if attendance}
        <div class="p-5">
          <div class="flex items-start justify-between gap-3">
            <p
              class="text-4xl font-bold tracking-tight {attendance.overall.percent === null
                ? 'text-ink-3'
                : attendance.overall.percent < attendance.threshold
                  ? 'text-absent-ink'
                  : 'text-present-ink'}"
            >
              {attendance.overall.percent ?? "—"}<span class="text-lg font-semibold">%</span>
            </p>
            <p class="mt-1 text-right text-xs text-ink-3">
              {attendance.overall.total} pertemuan<br />{attendance.classes.length} kelas
            </p>
          </div>
          <div
            role="progressbar"
            aria-label="Kehadiran sekolah"
            aria-valuemin="0"
            aria-valuemax="100"
            aria-valuenow={attendance.overall.percent ?? 0}
            class="mt-4 h-2 overflow-hidden rounded-full bg-sunken"
          >
            <div
              class="h-full rounded-full {attendance.overall.percent !== null && attendance.overall.percent < attendance.threshold
                ? 'bg-absent'
                : 'bg-present'}"
              style="width: {attendance.overall.percent ?? 0}%"
            ></div>
          </div>
          <dl class="mt-4 grid grid-cols-2 gap-3">
            <div class="rounded-[var(--radius-control)] bg-sunken/70 px-3 py-2.5">
              <dt class="text-[11px] font-semibold text-ink-3 uppercase">Siswa</dt>
              <dd class="mt-0.5 text-lg font-bold text-ink">{attendance.students.total}</dd>
            </div>
            <div class="rounded-[var(--radius-control)] bg-sunken/70 px-3 py-2.5">
              <dt class="text-[11px] font-semibold text-ink-3 uppercase">Di bawah {attendance.threshold}%</dt>
              <dd
                class="mt-0.5 text-lg font-bold {attendance.students.under_threshold > 0
                  ? 'text-absent-ink'
                  : 'text-ink'}"
              >
                {attendance.students.under_threshold}
              </dd>
            </div>
          </dl>
        </div>
      {:else}
        <div class="p-5">
          <p class={empty}>Belum ada data kehadiran tahun ini</p>
        </div>
      {/if}
    </section>

    <!-- Classes Overview -->
    <section
      aria-labelledby="classes-overview-heading"
      class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] overflow-hidden"
    >
      <div class="flex items-center justify-between border-b border-rule px-5 py-3.5">
        <div>
          <h3 id="classes-overview-heading" class="font-bold text-ink">Status Kelas</h3>
          <p class="text-xs text-ink-3">Wali kelas & jumlah siswa</p>
        </div>
        <a href="/admin/kelas" class="inline-flex min-h-10 items-center rounded-[var(--radius-control)] px-2.5 text-sm font-semibold text-action hover:bg-sunken">
          Lihat semua
        </a>
      </div>

      {#if loading}
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-3.5 animate-pulse">
              <div class="h-4 w-36 rounded bg-sunken"></div>
              <div class="h-4 w-16 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      {:else if groups.length === 0}
        <div class="p-5">
          <p class={empty}>Belum ada kelas pada tahun ajaran aktif</p>
        </div>
      {:else}
        <ul class="divide-y divide-rule">
          {#each groups.slice(0, 6) as g (g.id)}
            <li class="flex min-h-14 items-center justify-between gap-3 px-5 py-3">
              <div class="flex min-w-0 items-center gap-3">
                <span class="inline-flex h-8 min-w-12 items-center justify-center rounded-[var(--radius-chip)] bg-sunken px-2 text-sm font-bold text-ink">
                  {g.name}
                </span>
                <div class="min-w-0">
                  <p class="truncate text-sm font-semibold {g.homeroom_teacher ? 'text-ink' : 'text-late-ink'}">
                    {g.homeroom_teacher ?? "Belum ada wali kelas"}
                  </p>
                  <p class="text-xs text-ink-3">Tingkat {g.grade_level}</p>
                </div>
              </div>
              <span class="shrink-0 text-sm text-ink-2">
                <b class="font-bold text-ink">{g.students}</b> siswa
              </span>
            </li>
          {/each}
        </ul>
      {/if}
    </section>

    <!-- Recent Accounts Activity -->
    {#if isAdmin}
    <section
      aria-labelledby="accounts-overview-heading"
      class="rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] overflow-hidden"
    >
      <div class="flex items-center justify-between border-b border-rule px-5 py-3.5">
        <div>
          <h3 id="accounts-overview-heading" class="font-bold text-ink">Aktivitas Akun</h3>
          <p class="text-xs text-ink-3">{activeAccounts} dari {accounts.length} akun aktif</p>
        </div>
        <a href="/admin/akun" class="inline-flex min-h-10 items-center rounded-[var(--radius-control)] px-2.5 text-sm font-semibold text-action hover:bg-sunken">
          Kelola akun
        </a>
      </div>

      {#if loading}
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-3.5 animate-pulse">
              <div class="h-4 w-40 rounded bg-sunken"></div>
              <div class="h-4 w-20 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      {:else if recentAccounts.length === 0}
        <div class="p-5">
          <p class={empty}>Belum ada akun terdaftar</p>
        </div>
      {:else}
        <ul class="divide-y divide-rule">
          {#each recentAccounts as a (a.id)}
            <li class="flex min-h-14 items-center justify-between gap-3 px-5 py-3">
              <div class="min-w-0">
                <div class="flex flex-wrap items-center gap-1.5">
                  <span class="truncate text-sm font-semibold {a.is_active ? 'text-ink' : 'text-ink-3 line-through'}">
                    {a.name}
                  </span>
                  {#each a.roles as r (r)}
                    <span class="rounded-[var(--radius-chip)] bg-sunken px-2 py-0.5 text-[11px] font-semibold text-ink-2">
                      {ROLE_LABEL[r] ?? r}
                    </span>
                  {/each}
                </div>
                <p class="truncate text-xs text-ink-3">{a.email}</p>
              </div>
              <span class="shrink-0 text-right text-xs text-ink-3">
                {formatDate(a.last_login_at)}
              </span>
            </li>
          {/each}
        </ul>
      {/if}
    </section>
    {/if}
  </div>
</div>
