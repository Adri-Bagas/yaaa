<script lang="ts">
  import { admin, type AdminTeacher } from "$lib/admin";
  import { session } from "$lib/api";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let teachers = $state<AdminTeacher[] | null>(null);
  let error = $state("");

  const isAdmin = $derived(session.user?.roles?.includes("admin") ?? false);

  let modalOpen = $state(false);
  let editing = $state<AdminTeacher | null>(null);
  const blank = { name: "", employee_number: "", email: "", password: "" };
  let f = $state({ ...blank });
  let formError = $state("");
  let saving = $state(false);
  let created = $state("");

  const load = () =>
    admin
      .get<AdminTeacher[]>("/teachers")
      .then((t) => (teachers = t))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  function openCreate() {
    editing = null;
    f = { ...blank };
    formError = "";
    modalOpen = true;
  }

  function openEdit(t: AdminTeacher) {
    editing = t;
    f = { name: t.name, employee_number: t.employee_number, email: "", password: "" };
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
        await admin.put(`/teachers/${editing.id}`, {
          name: f.name,
          employee_number: f.employee_number,
        });
        created = `Data ${f.name} disimpan`;
      } else {
        await admin.post("/accounts", { kind: "teacher", ...f });
        created = `Akun ${f.name} dibuat`;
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

<Section title="Guru" hint="Wali kelas diatur di bagian Kelas, jadwal mengajar di bagian Jadwal">
  {#snippet tools()}
    {#if isAdmin}
      <button type="button" onclick={openCreate} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
        <Icon name="plus" size={16} />
        <span>Tambah guru</span>
      </button>
    {/if}
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if created}<p role="status" class="mb-4 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}

    {#if teachers === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="space-y-1.5">
                <div class="h-4 w-44 rounded bg-sunken"></div>
                <div class="h-3 w-36 rounded bg-sunken"></div>
              </div>
              <div class="h-4 w-20 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if teachers.length === 0}
      <p class={empty}>Belum ada guru</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each teachers as t (t.id)}
          <li class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
            <div class="flex items-start justify-between gap-3">
              <div class="min-w-0">
                <p class="font-semibold text-ink">{t.name}</p>
                <p class="mt-0.5 text-[13px] text-ink-3">NIP {t.employee_number}</p>
                {#if t.email}<p class="mt-0.5 truncate text-[13px] text-ink-2">{t.email}</p>{/if}
              </div>
              <div class="shrink-0 text-right">
                <p class="text-sm text-ink-2"><b class="font-bold text-ink">{t.lessons}</b> jam/minggu</p>
                {#if t.homeroom_of.length}
                  <span class="mt-1 inline-block rounded-[var(--radius-chip)] bg-action-soft px-2 py-0.5 text-xs font-semibold text-action">
                    Wali {t.homeroom_of.join(", ")}
                  </span>
                {/if}
              </div>
            </div>
            <div class="mt-2 flex justify-end gap-1">
              <a href={`/admin/guru/${t.id}`} class={textButton}>Profil</a>
              <button type="button" onclick={() => openEdit(t)} class={textButton}>Ubah profil</button>
            </div>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar guru" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Nama</th>
                <th scope="col" class="px-5 py-3.5">NIP</th>
                <th scope="col" class="px-5 py-3.5">Wali Kelas</th>
                <th scope="col" class="px-5 py-3.5 text-right">Beban Mengajar</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each teachers as t (t.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5">
                    <p class="font-semibold text-ink">{t.name}</p>
                    {#if t.email}<p class="text-xs text-ink-3">{t.email}</p>{/if}
                  </td>
                  <td class="px-5 py-3.5 font-mono text-[13px] text-ink-2">{t.employee_number}</td>
                  <td class="px-5 py-3.5">
                    {#if t.homeroom_of.length}
                      <span class="inline-flex rounded-[var(--radius-chip)] bg-action-soft px-2.5 py-0.5 text-xs font-semibold text-action">
                        {t.homeroom_of.join(", ")}
                      </span>
                    {:else}
                      <span class="text-ink-3">—</span>
                    {/if}
                  </td>
                  <td class="px-5 py-3.5 text-right text-ink-2">
                    <b class="font-bold text-ink">{t.lessons}</b> jam/minggu
                  </td>
                  <td class="px-5 py-3.5 text-right">
                    <a href={`/admin/guru/${t.id}`} class={textButton}>Profil</a>
                    <button type="button" onclick={() => openEdit(t)} class={textButton}>Ubah</button>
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

<FormModal bind:open={modalOpen} title={editing ? "Ubah guru" : "Tambah guru"} onclose={() => (editing = null)}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama lengkap</span>
      <input bind:value={f.name} required maxlength="120" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">NIP atau nomor pegawai</span>
      <input bind:value={f.employee_number} required maxlength="30" inputmode="numeric" class={field} />
    </label>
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
        {saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah guru"}
      </button>
    </div>
  </form>
</FormModal>
