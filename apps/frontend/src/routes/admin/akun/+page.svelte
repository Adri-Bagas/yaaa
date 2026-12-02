<script lang="ts">
  import { session } from "$lib/api";
  import { ROLE_LABEL, admin, type Account } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let accounts = $state<Account[] | null>(null);
  let query = $state("");
  let error = $state("");

  // Reset password for one account at a time
  let resetting = $state<number | null>(null);
  let newPassword = $state("");
  let rowError = $state("");
  let rowNote = $state<{ id: number; text: string } | null>(null);
  let busy = $state(false);

  // New TU account
  const blank = { name: "", employee_number: "", email: "", password: "" };
  let f = $state({ ...blank });
  let formError = $state("");
  let saving = $state(false);
  let created = $state("");

  const load = () =>
    admin
      .get<Account[]>(`/accounts${query.trim() ? `?q=${encodeURIComponent(query.trim())}` : ""}`)
      .then((a) => (accounts = a))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  let timer: ReturnType<typeof setTimeout>;
  const search = () => {
    clearTimeout(timer);
    timer = setTimeout(load, 250);
  };

  function startReset(a: Account) {
    resetting = resetting === a.id ? null : a.id;
    newPassword = "";
    rowError = "";
  }

  async function reset(e: SubmitEvent, a: Account) {
    e.preventDefault();
    busy = true;
    rowError = "";
    try {
      await admin.post(`/accounts/${a.id}/password`, { password: newPassword });
      rowNote = { id: a.id, text: `Kata sandi ${a.name} diganti. Berikan kata sandi baru secara langsung` };
      resetting = null;
    } catch (err) {
      handleError(err, (m) => (rowError = m));
    } finally {
      busy = false;
    }
  }

  async function toggle(a: Account) {
    if (a.is_active && !confirm(`Nonaktifkan akun ${a.name}? Akun ini tidak bisa masuk sampai diaktifkan lagi.`)) return;
    busy = true;
    rowError = "";
    try {
      const next = await admin.post<Account>(`/accounts/${a.id}/active`, { is_active: !a.is_active });
      accounts = (accounts ?? []).map((x) => (x.id === a.id ? next : x));
      rowNote = { id: a.id, text: next.is_active ? "Akun aktif lagi" : "Akun dinonaktifkan. Pemiliknya tidak bisa masuk" };
    } catch (err) {
      handleError(err, (m) => (rowNote = { id: a.id, text: m }));
    } finally {
      busy = false;
    }
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    created = "";
    try {
      await admin.post("/accounts", { kind: "admin", ...f });
      created = `Akun TU ${f.name} dibuat`;
      f = { ...blank };
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  const lastLogin = (iso: string | null) =>
    iso ? `Terakhir masuk ${new Date(iso).toLocaleDateString("id-ID", { day: "numeric", month: "short", year: "numeric" })}` : "Belum pernah masuk";
</script>

<Section title="Akun" hint="Akun siswa dan guru dibuat di bagian Siswa dan Guru">
  {#snippet tools()}
    <input type="search" bind:value={query} oninput={search} aria-label="Cari akun" placeholder="Cari nama atau email" class="{field} h-11 w-full sm:w-64" />
  {/snippet}
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if accounts === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if accounts.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Tidak ada akun yang cocok</p>
    {:else}
      <ul class="border-t border-rule">
        {#each accounts as a (a.id)}
          <li class="border-b border-rule px-5 py-3 lg:px-3 {resetting === a.id ? 'bg-raised' : ''}">
            <div class="flex flex-wrap items-center justify-between gap-x-3 gap-y-1">
              <span class="min-w-0">
                <span class="flex items-center gap-2">
                  <span class="truncate font-semibold {a.is_active ? '' : 'text-ink-3 line-through'}">{a.name}</span>
                  {#each a.roles as r (r)}<span class="rounded-[6px] bg-sunken px-2 py-0.5 text-[12px] font-semibold text-ink-2">{ROLE_LABEL[r] ?? r}</span>{/each}
                  {#if !a.is_active}<span class="rounded-[6px] bg-absent-soft px-2 py-0.5 text-[12px] font-semibold text-absent-ink">Nonaktif</span>{/if}
                </span>
                <span class="block truncate text-[13px] text-ink-3">{a.email} · {lastLogin(a.last_login_at)}</span>
              </span>
              <span class="-mr-3 flex shrink-0">
                <button type="button" onclick={() => startReset(a)} aria-expanded={resetting === a.id} class={textButton}>Atur ulang sandi</button>
                {#if a.id !== session.user?.id}
                  <button type="button" disabled={busy} onclick={() => toggle(a)} class="{a.is_active ? textButton.replace('text-action', 'text-absent-ink') : textButton}">{a.is_active ? "Nonaktifkan" : "Aktifkan"}</button>
                {/if}
              </span>
            </div>
            {#if rowNote?.id === a.id}<p role="status" class="mt-2 text-sm text-ink-2">{rowNote.text}</p>{/if}
            {#if resetting === a.id}
              <form class="mt-3 flex flex-col gap-3 sm:flex-row sm:items-end" onsubmit={(e) => reset(e, a)}>
                <label class="flex flex-1 flex-col gap-1.5">
                  <span class="text-sm font-semibold">Kata sandi baru untuk {a.name}</span>
                  <input type="text" bind:value={newPassword} required minlength="8" autocomplete="new-password" class={field} />
                </label>
                <div class="flex gap-3">
                  <button type="submit" disabled={busy} class={primary}>{busy ? "Menyimpan…" : "Simpan"}</button>
                  <button type="button" onclick={() => (resetting = null)} class={secondary}>Batal</button>
                </div>
              </form>
              {#if rowError}<p role="alert" class="mt-3 {alert}">{rowError}</p>{/if}
            {/if}
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">Tambah akun TU</h3>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama lengkap</span><input bind:value={f.name} required maxlength="120" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nomor pegawai</span><input bind:value={f.employee_number} required maxlength="30" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Email untuk masuk</span><input type="email" bind:value={f.email} required autocomplete="off" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Kata sandi awal</span><input type="text" bind:value={f.password} required minlength="8" autocomplete="new-password" class={field} /><span class="text-[13px] text-ink-3">Minimal 8 karakter</span></label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      {#if created}<p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}
      <button type="submit" disabled={saving} class={primary}>{saving ? "Menyimpan…" : "Tambah akun TU"}</button>
    </form>
  {/snippet}
</Section>
