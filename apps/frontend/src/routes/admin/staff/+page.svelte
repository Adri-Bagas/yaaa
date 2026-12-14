<script lang="ts">
  import { admin, type AdminStaff } from "$lib/admin";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let staffs = $state<AdminStaff[] | null>(null);
  let query = $state("");
  let error = $state("");

  let modalOpen = $state(false);
  let editing = $state<AdminStaff | null>(null);
  let f = $state({ name: "", employee_number: "" });
  let formError = $state("");
  let saving = $state(false);
  let saved = $state("");

  const load = () =>
    admin
      .get<AdminStaff[]>(`/staffs${query.trim() ? `?q=${encodeURIComponent(query.trim())}` : ""}`)
      .then((s) => (staffs = s))
      .catch((e) => handleError(e, (m) => (error = m)));

  $effect(() => {
    load();
  });

  let timer: ReturnType<typeof setTimeout>;
  const search = () => {
    clearTimeout(timer);
    timer = setTimeout(load, 250);
  };

  function openEdit(s: AdminStaff) {
    editing = s;
    f = { name: s.name, employee_number: s.employee_number };
    formError = "";
    modalOpen = true;
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    if (!editing) return;
    saving = true;
    formError = "";
    saved = "";
    try {
      await admin.put(`/staffs/${editing.id}`, {
        name: f.name,
        employee_number: f.employee_number,
      });
      saved = `Data ${f.name} disimpan`;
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

<Section title="Staff" hint="Tenaga kependidikan (TU). Akun login diatur oleh admin di bagian Akun">
  {#snippet tools()}
    <input
      type="search"
      bind:value={query}
      oninput={search}
      aria-label="Cari staff"
      placeholder="Cari nama atau nomor pegawai"
      class="{field} h-11 w-full sm:w-64"
    />
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if saved}<p role="status" class="mb-4 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{saved}</p>{/if}

    {#if staffs === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="space-y-1.5">
                <div class="h-4 w-44 rounded bg-sunken"></div>
                <div class="h-3 w-32 rounded bg-sunken"></div>
              </div>
              <div class="h-4 w-16 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if staffs.length === 0}
      <p class={empty}>{query ? "Tidak ada staff yang cocok" : "Belum ada data staff"}</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each staffs as s (s.id)}
          <li class="rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
            <p class="font-semibold text-ink">{s.name}</p>
            <p class="mt-0.5 text-[13px] text-ink-3">NIP {s.employee_number}</p>
            {#if s.email}<p class="mt-0.5 truncate text-[13px] text-ink-2">{s.email}</p>{/if}
            <div class="mt-2 flex justify-end gap-1">
              <a href={`/admin/staff/${s.id}`} class={textButton}>Profil</a>
              <button type="button" onclick={() => openEdit(s)} class={textButton}>Ubah profil</button>
            </div>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar staff" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Nama</th>
                <th scope="col" class="px-5 py-3.5">Nomor pegawai</th>
                <th scope="col" class="px-5 py-3.5">Email</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each staffs as s (s.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5 font-semibold text-ink">{s.name}</td>
                  <td class="px-5 py-3.5 font-mono text-[13px] text-ink-2">{s.employee_number}</td>
                  <td class="px-5 py-3.5 text-ink-2">{s.email ?? "—"}</td>
                  <td class="px-5 py-3.5 text-right">
                    <a href={`/admin/staff/${s.id}`} class={textButton}>Profil</a>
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

<FormModal bind:open={modalOpen} title="Ubah staff" onclose={() => (editing = null)}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama lengkap</span>
      <input bind:value={f.name} required maxlength="120" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nomor pegawai</span>
      <input bind:value={f.employee_number} required maxlength="30" class={field} />
    </label>
    <p class="rounded-[var(--radius-control)] bg-sunken px-3 py-2 text-[13px] text-ink-2">
      Email masuk dan kata sandi tidak diubah dari sini.
    </p>
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-end">
      <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Batal</button>
      <button type="submit" disabled={saving} class="{primary} h-11 sm:w-auto">{saving ? "Menyimpan…" : "Simpan perubahan"}</button>
    </div>
  </form>
</FormModal>
