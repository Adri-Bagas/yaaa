<script lang="ts">
  import { admin, type AcademicYear, type AdminStudent, type AdminTeacher, type GroupStudent, type StudyGroup } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let years = $state<AcademicYear[]>([]);
  let yearId = $state("");
  let groups = $state<StudyGroup[] | null>(null);
  let teachers = $state<AdminTeacher[]>([]);
  let error = $state("");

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
    edit(null);
    loadGroups();
  });

  function edit(g: StudyGroup | null) {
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
      const saved = editing ? await admin.put<StudyGroup>(`/study-groups/${editing.id}`, body) : await admin.post<StudyGroup>("/study-groups", body);
      await loadGroups();
      edit(groups?.find((g) => g.id === saved.id) ?? null);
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

  async function unenroll(m: GroupStudent) {
    if (!editing || !confirm(`Keluarkan ${m.name} dari kelas ${editing.name}?`)) return;
    try {
      await admin.del(`/enrollments/${m.enrollment_id}`);
      await Promise.all([loadMembers(editing.id), loadGroups()]);
    } catch (err) {
      handleError(err, (msg) => (memberError = msg));
    }
  }
</script>

<Section title="Kelas" hint="Pilih kelas untuk mengubahnya atau mengatur siswanya">
  {#snippet tools()}
    {#if years.length}
      <label class="flex items-center gap-2 text-sm font-semibold whitespace-nowrap">
        Tahun ajaran
        <select bind:value={yearId} class="{field} h-11 w-auto">
          {#each years as y (y.id)}<option value={String(y.id)}>{y.year}{y.is_active ? " (aktif)" : ""}</option>{/each}
        </select>
      </label>
    {/if}
  {/snippet}
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if !years.length && !error}
      <p class="mx-5 {empty} lg:mx-0">Buat tahun ajaran dulu di bagian Tahun ajaran</p>
    {:else if groups === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if groups.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Belum ada kelas di tahun ajaran ini</p>
    {:else}
      <ul class="border-t border-rule">
        {#each groups as g (g.id)}
          <li class="border-b border-rule">
            <button type="button" aria-pressed={editing?.id === g.id} onclick={() => edit(g)} class="grid min-h-16 w-full grid-cols-[68px_1fr_auto] items-center text-left transition-colors hover:bg-raised {editing?.id === g.id ? 'bg-raised' : ''}">
              <span class="pl-5 text-lg font-bold lg:pl-3">{g.name}</span>
              <span class="min-w-0 border-l border-rule py-3 pl-3">
                <span class="block truncate font-semibold">{g.homeroom_teacher ?? "Belum ada wali kelas"}</span>
                <span class="block text-[13px] text-ink-3">Tingkat {g.grade_level}</span>
              </span>
              <span class="pr-5 pl-2 text-right text-sm text-ink-2 lg:pr-3"><b class="font-bold text-ink">{g.students}</b> siswa</span>
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">{editing ? `Ubah kelas ${editing.name}` : "Tambah kelas"}</h3>
      <div class="grid grid-cols-2 gap-3">
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama</span><input bind:value={name} required maxlength="20" placeholder="7C" class={field} /></label>
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Tingkat</span><input type="number" bind:value={grade} required min="1" max="12" class={field} /></label>
      </div>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Wali kelas</span>
        <select bind:value={homeroom} class={field}>
          <option value="">Belum ditentukan</option>
          {#each teachers as t (t.id)}<option value={String(t.id)}>{t.name}</option>{/each}
        </select>
      </label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      <button type="submit" disabled={saving || !yearId} class={primary}>{saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah kelas"}</button>
      {#if editing}<button type="button" onclick={() => edit(null)} class={secondary}>Tambah kelas lain</button>{/if}
    </form>

    {#if editing}
      <section aria-labelledby="anggota" class="mt-8">
        <h3 id="anggota" class="font-bold">Siswa kelas {editing.name}</h3>
        <label class="mt-3 flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Tambahkan siswa</span>
          <input type="search" bind:value={query} oninput={search} placeholder="Cari nama atau NIS" class={field} />
        </label>
        {#if results.length}
          <ul class="mt-2 border-t border-rule">
            {#each results as s (s.id)}
              <li class="flex min-h-14 items-center justify-between gap-2 border-b border-rule py-1">
                <span class="min-w-0"><span class="block truncate font-semibold">{s.name}</span><span class="block text-[13px] text-ink-3">NIS {s.nis}{s.study_group ? ` · sekarang di ${s.study_group}` : ""}</span></span>
                {#if s.study_group_id === editing.id}
                  <span class="text-[13px] text-ink-3">Sudah di kelas ini</span>
                {:else}
                  <button type="button" onclick={() => enroll(s)} class={textButton}>{s.study_group ? "Pindahkan" : "Tambahkan"}</button>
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
          <ul class="mt-4 border-t border-rule">
            {#each members as m (m.enrollment_id)}
              <li class="flex min-h-14 items-center justify-between gap-2 border-b border-rule">
                <span class="min-w-0"><span class="block truncate font-semibold" title={m.name}>{m.name}</span><span class="block text-[13px] text-ink-3">NIS {m.nis}</span></span>
                <button type="button" onclick={() => unenroll(m)} class="inline-flex h-11 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-absent-ink hover:bg-absent-soft">Keluarkan</button>
              </li>
            {/each}
          </ul>
        {/if}
      </section>
    {/if}
  {/snippet}
</Section>
