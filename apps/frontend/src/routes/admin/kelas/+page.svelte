<script lang="ts">
  import { admin, type AcademicYear, type AdminStudent, type AdminTeacher, type GroupStudent, type StudyGroup } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let years = $state<AcademicYear[]>([]);
  let yearId = $state("");
  let groups = $state<StudyGroup[] | null>(null);
  let teachers = $state<AdminTeacher[]>([]);
  let error = $state("");

  let modalOpen = $state(false);
  let editing = $state<StudyGroup | null>(null);
  let name = $state("");
  let grade = $state("7");
  let homeroom = $state("");
  let formError = $state("");
  let saving = $state(false);

  // Students of the selected kelas, and adding one by search
  let members = $state<GroupStudent[] | null>(null);
  let query = $state("");
  let results = $state<AdminStudent[]>([]);
  let memberError = $state("");
  let pendingUnenroll = $state<GroupStudent | null>(null);
  let unenrolling = $state(false);

  $effect(() => {
    Promise.all([admin.get<AcademicYear[]>("/academic-years"), admin.get<AdminTeacher[]>("/teachers")])
      .then(([y, t]) => {
        years = y;
        teachers = t;
        yearId = String(y.find((x) => x.is_active)?.id ?? y[0]?.id ?? "");
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  const loadGroups = () =>
    admin
      .get<StudyGroup[]>(`/study-groups?academic_year_id=${yearId}`)
      .then((g) => (groups = g))
      .catch((e) => handleError(e, (m) => (error = m)));

  $effect(() => {
    if (!yearId) return;
    groups = null;
    edit(null, false);
    loadGroups();
  });

  function edit(g: StudyGroup | null, openModal = true) {
    editing = g;
    name = g?.name ?? "";
    grade = String(g?.grade_level ?? 7);
    homeroom = g?.homeroom_teacher_id ? String(g.homeroom_teacher_id) : "";
    formError = "";
    members = null;
    query = "";
    results = [];
    memberError = "";
    if (g) loadMembers(g.id);
    if (openModal) modalOpen = true;
  }

  const loadMembers = (id: number) =>
    admin
      .get<GroupStudent[]>(`/study-groups/${id}/students`)
      .then((m) => (members = m))
      .catch((e) => handleError(e, (m) => (memberError = m)));

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), grade_level: Number(grade), homeroom_teacher_id: homeroom ? Number(homeroom) : null, academic_year_id: Number(yearId) };
      if (editing) {
        await admin.put<StudyGroup>(`/study-groups/${editing.id}`, body);
        await loadGroups();
        modalOpen = false;
      } else {
        const saved = await admin.post<StudyGroup>("/study-groups", body);
        await loadGroups();
        edit(groups?.find((g) => g.id === saved.id) ?? saved, true);
      }
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  let searchTimer: ReturnType<typeof setTimeout>;
  function search() {
    clearTimeout(searchTimer);
    searchTimer = setTimeout(async () => {
      if (query.trim().length < 2) return (results = []);
      try {
        results = await admin.get<AdminStudent[]>(`/students?q=${encodeURIComponent(query.trim())}`);
      } catch (err) {
        handleError(err, (m) => (memberError = m));
      }
    }, 250);
  }

  async function enroll(s: AdminStudent) {
    if (!editing) return;
    memberError = "";
    try {
      await admin.post("/enrollments", { student_id: s.id, study_group_id: editing.id });
      query = "";
      results = [];
      await Promise.all([loadMembers(editing.id), loadGroups()]);
    } catch (err) {
      handleError(err, (m) => (memberError = m));
    }
  }

  async function confirmUnenroll() {
    if (!editing || !pendingUnenroll) return;
    unenrolling = true;
    try {
      await admin.del(`/enrollments/${pendingUnenroll.enrollment_id}`);
      await Promise.all([loadMembers(editing.id), loadGroups()]);
      pendingUnenroll = null;
    } catch (err) {
      handleError(err, (msg) => (memberError = msg));
    } finally {
      unenrolling = false;
    }
  }
</script>

<Section title="Kelas" hint="Pilih kelas untuk mengubahnya atau mengatur siswanya">
  {#snippet tools()}
    {#if years.length}
      <label class="flex w-full flex-col gap-1.5 text-sm font-semibold sm:w-auto sm:flex-row sm:items-center sm:gap-2.5">
        <span class="whitespace-nowrap">Tahun ajaran</span>
        <select bind:value={yearId} class="{field} h-11 w-full sm:w-auto">
          {#each years as y (y.id)}<option value={String(y.id)}>{y.year}{y.is_active ? " (aktif)" : ""}</option>{/each}
        </select>
      </label>
    {/if}
    <button type="button" disabled={!yearId} onclick={() => edit(null)} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
      <Icon name="plus" size={16} />
      <span>Tambah kelas</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if !years.length && !error}
      <p class={empty}>Buat tahun ajaran dulu di bagian Tahun ajaran</p>
    {:else if groups === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="flex items-center gap-3">
                <div class="h-8 w-12 rounded bg-sunken"></div>
                <div class="space-y-1.5">
                  <div class="h-4 w-32 rounded bg-sunken"></div>
                  <div class="h-3 w-20 rounded bg-sunken"></div>
                </div>
              </div>
              <div class="h-4 w-16 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if groups.length === 0}
      <p class={empty}>Belum ada kelas di tahun ajaran ini</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each groups as g (g.id)}
          <li class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
            <a
              href={`/admin/kelas/${g.id}`}
              class="flex min-h-16 w-full items-center justify-between gap-3 p-4 text-left transition-colors hover:bg-sunken/40"
            >
              <div class="flex min-w-0 items-center gap-3">
                <span class="inline-flex h-10 min-w-12 shrink-0 items-center justify-center rounded-[var(--radius-chip)] bg-sunken px-2 text-base font-bold text-ink">
                  {g.name}
                </span>
                <div class="min-w-0">
                  <p class="truncate font-semibold {g.homeroom_teacher ? 'text-ink' : 'text-late-ink'}">
                    {g.homeroom_teacher ?? "Belum ada wali kelas"}
                  </p>
                  <p class="text-[13px] text-ink-3">Tingkat {g.grade_level}</p>
                </div>
              </div>
              <span class="shrink-0 text-right text-sm text-ink-2">
                <b class="font-bold text-ink">{g.students}</b> siswa
              </span>
            </a>
            <div class="flex justify-end gap-1 border-t border-rule px-2 py-1">
              <a href={`/admin/kelas/${g.id}`} class={textButton}>Detail</a>
              <button type="button" onclick={() => edit(g)} class={textButton}>Kelola</button>
            </div>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar kelas" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Kelas</th>
                <th scope="col" class="px-5 py-3.5">Tingkat</th>
                <th scope="col" class="px-5 py-3.5">Wali Kelas</th>
                <th scope="col" class="px-5 py-3.5">Siswa</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each groups as g (g.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5">
                    <span class="inline-flex min-h-8 items-center rounded-[var(--radius-chip)] bg-sunken px-2.5 py-0.5 font-bold text-ink">
                      {g.name}
                    </span>
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">Tingkat {g.grade_level}</td>
                  <td class="px-5 py-3.5 font-medium {g.homeroom_teacher ? 'text-ink' : 'text-late-ink'}">
                    {g.homeroom_teacher ?? "Belum ada wali kelas"}
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">
                    <b class="font-bold text-ink">{g.students}</b> siswa
                  </td>
                  <td class="px-5 py-3.5 text-right">
                    <a href={`/admin/kelas/${g.id}`} class={textButton}>Detail</a>
                    <button
                      type="button"
                      onclick={() => edit(g)}
                      class="inline-flex min-h-10 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-action hover:bg-sunken"
                    >
                      Kelola
                    </button>
                  </td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      </div>
    {/if}
  {/snippet}
</Section>

<FormModal bind:open={modalOpen} title={editing ? `Kelola kelas ${editing.name}` : "Tambah kelas"}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Nama</span>
        <input bind:value={name} required maxlength="20" placeholder="7C" class={field} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Tingkat</span>
        <input type="number" bind:value={grade} required min="1" max="12" class={field} />
      </label>
    </div>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Wali kelas</span>
      <select bind:value={homeroom} class={field}>
        <option value="">Belum ditentukan</option>
        {#each teachers as t (t.id)}<option value={String(t.id)}>{t.name}</option>{/each}
      </select>
    </label>
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 sm:flex-row sm:justify-end">
      <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Tutup</button>
      <button type="submit" disabled={saving || !yearId} class="{primary} h-11 sm:w-auto">
        {saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah kelas"}
      </button>
    </div>
  </form>

  {#if editing}
    <section aria-labelledby="anggota" class="mt-6 border-t border-rule pt-6">
      <h3 id="anggota" class="text-base font-bold text-ink">Siswa kelas {editing.name}</h3>
      <label class="mt-3 flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Tambahkan siswa</span>
        <input type="search" bind:value={query} oninput={search} placeholder="Cari nama atau NIS" class={field} />
      </label>
      {#if results.length}
        <ul class="mt-2 divide-y divide-rule rounded-[var(--radius-control)] border border-rule bg-ground">
          {#each results as s (s.id)}
            <li class="flex min-h-14 items-center justify-between gap-2 px-3 py-2">
              <span class="min-w-0">
                <span class="block truncate text-sm font-semibold text-ink">{s.name}</span>
                <span class="block text-[12px] text-ink-3">NIS {s.nis}{s.study_group ? ` · sekarang di ${s.study_group}` : ""}</span>
              </span>
              {#if s.study_group_id === editing.id}
                <span class="shrink-0 text-xs font-semibold text-ink-3">Sudah di kelas</span>
              {:else}
                <button type="button" onclick={() => enroll(s)} class="{textButton} shrink-0">
                  {s.study_group ? "Pindahkan" : "Tambahkan"}
                </button>
              {/if}
            </li>
          {/each}
        </ul>
      {:else if query.trim().length >= 2}
        <p class="mt-2 text-sm text-ink-2">Tidak ada siswa yang cocok</p>
      {/if}
      {#if memberError}<p role="alert" class="mt-3 {alert}">{memberError}</p>{/if}
      {#if members === null}
        <p class="mt-3 text-sm text-ink-2">Memuat siswa…</p>
      {:else if members.length === 0}
        <p class="mt-3 {empty}">Belum ada siswa di kelas ini</p>
      {:else}
        <ul class="mt-4 divide-y divide-rule border-t border-rule">
          {#each members as m (m.enrollment_id)}
            <li class="flex min-h-14 items-center justify-between gap-2 py-2">
              <span class="min-w-0">
                <span class="block truncate text-sm font-semibold text-ink" title={m.name}>{m.name}</span>
                <span class="block text-[12px] text-ink-3">NIS {m.nis}</span>
              </span>
              <button
                type="button"
                onclick={() => (pendingUnenroll = m)}
                class="inline-flex h-11 shrink-0 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-absent-ink hover:bg-absent-soft"
              >
                Keluarkan
              </button>
            </li>
          {/each}
        </ul>
      {/if}
    </section>
  {/if}
</FormModal>

<ConfirmDialog
  open={pendingUnenroll !== null}
  title="Keluarkan siswa?"
  message={pendingUnenroll && editing ? `Keluarkan ${pendingUnenroll.name} dari kelas ${editing.name}?` : ""}
  confirmLabel="Keluarkan"
  variant="destructive"
  busy={unenrolling}
  onconfirm={confirmUnenroll}
/>
