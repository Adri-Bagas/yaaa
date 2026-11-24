<script lang="ts">
  import { admin, type AdminStudent, type StudyGroup } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary } from "$lib/ui/form";

  let students = $state<AdminStudent[] | null>(null);
  let groups = $state<StudyGroup[]>([]);
  let query = $state("");
  let error = $state("");

  const blank = { name: "", local_student_id: "", national_student_id: "", cohort_year: String(new Date().getFullYear()), email: "", password: "", group: "" };
  let f = $state({ ...blank });
  let formError = $state("");
  let saving = $state(false);
  let created = $state("");

  const load = () =>
    admin
      .get<AdminStudent[]>(`/students${query.trim() ? `?q=${encodeURIComponent(query.trim())}` : ""}`)
      .then((s) => (students = s))
      .catch((e) => handleError(e, (m) => (error = m)));

  $effect(() => {
    load();
    admin.get<StudyGroup[]>("/study-groups").then((g) => (groups = g)).catch(() => {});
  });

  let timer: ReturnType<typeof setTimeout>;
  const search = () => {
    clearTimeout(timer);
    timer = setTimeout(load, 250);
  };

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    created = "";
    try {
      await admin.post("/accounts", {
        kind: "student",
        name: f.name,
        email: f.email,
        password: f.password,
        local_student_id: f.local_student_id,
        national_student_id: f.national_student_id,
        cohort_year: f.cohort_year,
        study_group_id: f.group || null,
      });
      created = `Akun ${f.name} dibuat. Berikan email dan kata sandinya kepada siswa`;
      f = { ...blank };
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

<Section title="Siswa" hint="Siswa tahun ajaran aktif dan kelasnya">
  {#snippet tools()}
    <input type="search" bind:value={query} oninput={search} aria-label="Cari siswa" placeholder="Cari nama atau NIS" class="{field} h-11 w-full sm:w-64" />
  {/snippet}
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if students === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if students.length === 0}
      <p class="mx-5 {empty} lg:mx-0">{query ? "Tidak ada siswa yang cocok" : "Belum ada siswa"}</p>
    {:else}
      <ul class="border-t border-rule">
        {#each students as s (s.id)}
          <li class="grid min-h-16 grid-cols-[68px_1fr_auto] items-center border-b border-rule">
            <span class="pl-5 text-[13px] text-ink-3 lg:pl-3">{s.nis}</span>
            <span class="min-w-0 border-l border-rule py-3 pl-3">
              <span class="line-clamp-2 font-semibold" title={s.name}>{s.name}</span>
              <span class="block truncate text-[13px] text-ink-3">{s.email ?? "Belum punya akun"} · NISN {s.nisn}</span>
            </span>
            <span class="pr-5 pl-2 text-sm font-semibold lg:pr-3 {s.study_group ? '' : 'text-ink-3 font-normal'}">{s.study_group ?? "Tanpa kelas"}</span>
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">Tambah siswa</h3>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama lengkap</span><input bind:value={f.name} required maxlength="120" class={field} /></label>
      <div class="grid grid-cols-2 gap-3">
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">NIS</span><input bind:value={f.local_student_id} required maxlength="20" inputmode="numeric" class={field} /></label>
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">NISN</span><input bind:value={f.national_student_id} required maxlength="20" inputmode="numeric" class={field} /></label>
      </div>
      <div class="grid grid-cols-2 gap-3">
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Angkatan</span><input bind:value={f.cohort_year} required maxlength="4" inputmode="numeric" class={field} /></label>
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Kelas <span class="font-normal text-ink-3">(opsional)</span></span>
          <select bind:value={f.group} class={field}><option value="">Nanti</option>{#each groups as g (g.id)}<option value={String(g.id)}>{g.name}</option>{/each}</select>
        </label>
      </div>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Email untuk masuk</span><input type="email" bind:value={f.email} required autocomplete="off" class={field} /></label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Kata sandi awal</span>
        <input type="text" bind:value={f.password} required minlength="8" autocomplete="new-password" class={field} />
        <span class="text-[13px] text-ink-3">Minimal 8 karakter</span>
      </label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      {#if created}<p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}
      <button type="submit" disabled={saving} class={primary}>{saving ? "Menyimpan…" : "Tambah siswa"}</button>
    </form>
  {/snippet}
</Section>
