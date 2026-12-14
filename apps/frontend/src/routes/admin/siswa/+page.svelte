<script lang="ts">
  import { admin, type AdminStudent, type StudyGroup } from "$lib/admin";
  import { session } from "$lib/api";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let students = $state<AdminStudent[] | null>(null);
  let groups = $state<StudyGroup[]>([]);
  let query = $state("");
  let error = $state("");

  const isAdmin = $derived(session.user?.roles?.includes("admin") ?? false);

  let modalOpen = $state(false);
  let editing = $state<AdminStudent | null>(null);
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

  function openCreate() {
    editing = null;
    f = { ...blank };
    formError = "";
    modalOpen = true;
  }

  function openEdit(s: AdminStudent) {
    editing = s;
    f = {
      name: s.name,
      local_student_id: s.nis,
      national_student_id: s.nisn,
      cohort_year: s.cohort_year,
      email: "",
      password: "",
      group: "",
    };
    formError = "";
    modalOpen = true;
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    created = "";
    try {
      if (editing) {
        await admin.put(`/students/${editing.id}`, {
          name: f.name,
          local_student_id: f.local_student_id,
          national_student_id: f.national_student_id,
          cohort_year: f.cohort_year,
        });
        created = `Data ${f.name} disimpan`;
      } else {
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
      }
      modalOpen = false;
      editing = null;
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
    <input
      type="search"
      bind:value={query}
      oninput={search}
      aria-label="Cari siswa"
      placeholder="Cari nama atau NIS"
      class="{field} h-11 w-full sm:w-64"
    />
    {#if isAdmin}
      <button type="button" onclick={openCreate} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
        <Icon name="plus" size={16} />
        <span>Tambah siswa</span>
      </button>
    {/if}
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if created}<p role="status" class="mb-4 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}

    {#if students === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="space-y-1.5">
                <div class="h-4 w-44 rounded bg-sunken"></div>
                <div class="h-3 w-32 rounded bg-sunken"></div>
              </div>
              <div class="h-6 w-14 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if students.length === 0}
      <p class={empty}>{query ? "Tidak ada siswa yang cocok" : "Belum ada siswa"}</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each students as s (s.id)}
          <li class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="font-semibold text-ink">{s.name}</p>
                <p class="mt-0.5 text-[13px] text-ink-3">NIS {s.nis} · NISN {s.nisn}</p>
                <p class="mt-0.5 truncate text-[13px] text-ink-2">{s.email ?? "Belum punya akun"}</p>
              </div>
              <span
                class="shrink-0 rounded-[var(--radius-chip)] px-2.5 py-1 text-xs font-semibold {s.study_group
                  ? 'bg-action-soft text-action'
                  : 'bg-sunken text-ink-3'}"
              >
                {s.study_group ?? "Tanpa kelas"}
              </span>
            </div>
            <div class="mt-2 flex justify-end gap-1">
              <a href={`/admin/siswa/${s.id}`} class={textButton}>Profil</a>
              <button type="button" onclick={() => openEdit(s)} class={textButton}>Ubah profil</button>
            </div>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar siswa" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">NIS</th>
                <th scope="col" class="px-5 py-3.5">Nama</th>
                <th scope="col" class="px-5 py-3.5">NISN</th>
                <th scope="col" class="px-5 py-3.5">Kelas</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each students as s (s.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5 font-mono text-[13px] text-ink-2">{s.nis}</td>
                  <td class="px-5 py-3.5">
                    <p class="font-semibold text-ink">{s.name}</p>
                    <p class="text-xs text-ink-3">{s.email ?? "Belum punya akun"}</p>
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">{s.nisn}</td>
                  <td class="px-5 py-3.5">
                    <span
                      class="inline-flex rounded-[var(--radius-chip)] px-2.5 py-0.5 text-xs font-semibold {s.study_group
                        ? 'bg-action-soft text-action'
                        : 'bg-sunken text-ink-3'}"
                    >
                      {s.study_group ?? "Tanpa kelas"}
                    </span>
                  </td>
                  <td class="px-5 py-3.5 text-right">
                    <a href={`/admin/siswa/${s.id}`} class={textButton}>Profil</a>
                    <button type="button" onclick={() => openEdit(s)} class={textButton}>Ubah</button>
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

<FormModal bind:open={modalOpen} title={editing ? "Ubah siswa" : "Tambah siswa"} onclose={() => (editing = null)}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama lengkap</span>
      <input bind:value={f.name} required maxlength="120" class={field} />
    </label>
    <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">NIS</span>
        <input bind:value={f.local_student_id} required maxlength="20" inputmode="numeric" class={field} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">NISN</span>
        <input bind:value={f.national_student_id} required maxlength="20" inputmode="numeric" class={field} />
      </label>
    </div>
    <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Angkatan</span>
        <input bind:value={f.cohort_year} required maxlength="4" inputmode="numeric" class={field} />
      </label>
      {#if !editing}
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Kelas <span class="font-normal text-ink-3">(opsional)</span></span>
          <select bind:value={f.group} class={field}>
            <option value="">Nanti</option>
            {#each groups as g (g.id)}<option value={String(g.id)}>{g.name}</option>{/each}
          </select>
        </label>
      {/if}
    </div>
    {#if !editing}
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Email untuk masuk</span>
        <input type="email" bind:value={f.email} required autocomplete="off" class={field} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Kata sandi awal</span>
        <input type="text" bind:value={f.password} required minlength="8" autocomplete="new-password" class={field} />
        <span class="text-[13px] text-ink-3">Minimal 8 karakter</span>
      </label>
    {:else}
      <p class="rounded-[var(--radius-control)] bg-sunken px-3 py-2 text-[13px] text-ink-2">
        Email masuk dan kata sandi tidak diubah dari sini.
      </p>
    {/if}
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-end">
      <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Batal</button>
      <button type="submit" disabled={saving} class="{primary} h-11 sm:w-auto">
        {saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah siswa"}
      </button>
    </div>
  </form>
</FormModal>
