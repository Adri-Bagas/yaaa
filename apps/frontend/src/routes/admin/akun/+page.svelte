<script lang="ts">
  import { api, session } from "$lib/api";
  import { ROLE_LABEL, admin, type Account } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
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
  let pendingDeactivate = $state<Account | null>(null);
  let pendingDevice = $state<Account | null>(null);

  // New TU account modal
  let modalOpen = $state(false);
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

  function openCreate() {
    f = { ...blank };
    formError = "";
    modalOpen = true;
  }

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

  function handleToggleClick(a: Account) {
    if (a.is_active) {
      pendingDeactivate = a;
    } else {
      executeToggle(a);
    }
  }

  async function executeToggle(a: Account) {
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
      pendingDeactivate = null;
    }
  }

  // A lost phone blocks the account until its device key is revoked.
  async function executeDeviceReset(a: Account) {
    busy = true;
    rowError = "";
    try {
      await api(`/auth/devices/${a.id}`, { method: "DELETE" });
      rowNote = { id: a.id, text: `Perangkat ${a.name} direset. Pemilik harus mendaftarkan perangkat baru saat masuk` };
    } catch (err) {
      handleError(err, (m) => (rowNote = { id: a.id, text: m }));
    } finally {
      busy = false;
      pendingDevice = null;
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
      modalOpen = false;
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
    <input
      type="search"
      bind:value={query}
      oninput={search}
      aria-label="Cari akun"
      placeholder="Cari nama atau email"
      class="{field} h-11 w-full sm:w-64"
    />
    <button type="button" onclick={openCreate} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
      <Icon name="plus" size={16} />
      <span>Tambah akun TU</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if created}<p role="status" class="mb-4 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}

    {#if accounts === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="space-y-1.5">
                <div class="h-4 w-44 rounded bg-sunken"></div>
                <div class="h-3 w-52 rounded bg-sunken"></div>
              </div>
              <div class="h-8 w-24 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if accounts.length === 0}
      <p class={empty}>Tidak ada akun yang cocok</p>
    {:else}
      <ul class="space-y-3">
        {#each accounts as a (a.id)}
          <li
            class="rounded-[var(--radius-card)] border p-4 shadow-[var(--shadow-card)] transition-colors {resetting === a.id
              ? 'border-action bg-raised'
              : 'border-rule bg-raised'}"
          >
            <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
              <div class="min-w-0">
                <div class="flex flex-wrap items-center gap-1.5">
                  <span class="truncate font-semibold {a.is_active ? 'text-ink' : 'text-ink-3 line-through'}">{a.name}</span>
                  {#each a.roles as r (r)}
                    <span class="rounded-[var(--radius-chip)] bg-sunken px-2 py-0.5 text-[12px] font-semibold text-ink-2">
                      {ROLE_LABEL[r] ?? r}
                    </span>
                  {/each}
                  {#if !a.is_active}
                    <span class="rounded-[var(--radius-chip)] bg-absent-soft px-2 py-0.5 text-[12px] font-semibold text-absent-ink">
                      Nonaktif
                    </span>
                  {/if}
                </div>
                <p class="mt-0.5 truncate text-[13px] text-ink-3">{a.email} · {lastLogin(a.last_login_at)}</p>
              </div>
              <div class="flex flex-wrap items-center gap-1 sm:shrink-0">
                <button type="button" onclick={() => startReset(a)} aria-expanded={resetting === a.id} class={textButton}>
                  Atur ulang sandi
                </button>
                <button type="button" disabled={busy} onclick={() => (pendingDevice = a)} class={textButton}>
                  Reset perangkat
                </button>
                {#if a.id !== session.user?.id}
                  <button
                    type="button"
                    disabled={busy}
                    onclick={() => handleToggleClick(a)}
                    class={a.is_active ? textButton.replace("text-action", "text-absent-ink") : textButton}
                  >
                    {a.is_active ? "Nonaktifkan" : "Aktifkan"}
                  </button>
                {/if}
              </div>
            </div>

            {#if rowNote?.id === a.id}
              <p role="status" class="mt-2.5 rounded-[var(--radius-control)] bg-sunken px-3 py-2 text-sm text-ink-2">
                {rowNote.text}
              </p>
            {/if}

            {#if resetting === a.id}
              <form class="mt-3 flex flex-col gap-3 border-t border-rule pt-3 sm:flex-row sm:items-end" onsubmit={(e) => reset(e, a)}>
                <label class="flex flex-1 flex-col gap-1.5">
                  <span class="text-sm font-semibold">Kata sandi baru untuk {a.name}</span>
                  <input type="text" bind:value={newPassword} required minlength="8" autocomplete="new-password" class={field} />
                </label>
                <div class="flex gap-2.5">
                  <button type="submit" disabled={busy} class="{primary} flex-1 sm:flex-none">{busy ? "Menyimpan…" : "Simpan"}</button>
                  <button type="button" onclick={() => (resetting = null)} class="{secondary} flex-1 sm:flex-none">Batal</button>
                </div>
              </form>
              {#if rowError}<p role="alert" class="mt-3 {alert}">{rowError}</p>{/if}
            {/if}
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
</Section>

<FormModal bind:open={modalOpen} title="Tambah akun TU">
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama lengkap</span>
      <input bind:value={f.name} required maxlength="120" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nomor pegawai</span>
      <input bind:value={f.employee_number} required maxlength="30" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Email untuk masuk</span>
      <input type="email" bind:value={f.email} required autocomplete="off" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Kata sandi awal</span>
      <input type="text" bind:value={f.password} required minlength="8" autocomplete="new-password" class={field} />
      <span class="text-[13px] text-ink-3">Minimal 8 karakter</span>
    </label>
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-end">
      <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Batal</button>
      <button type="submit" disabled={saving} class="{primary} h-11 sm:w-auto">{saving ? "Menyimpan…" : "Tambah akun TU"}</button>
    </div>
  </form>
</FormModal>

<ConfirmDialog
  open={pendingDeactivate !== null}
  title="Nonaktifkan akun?"
  message={pendingDeactivate ? `Nonaktifkan akun ${pendingDeactivate.name}? Akun ini tidak bisa masuk sampai diaktifkan lagi.` : ""}
  confirmLabel="Nonaktifkan"
  variant="destructive"
  {busy}
  onconfirm={() => {
    if (pendingDeactivate) return executeToggle(pendingDeactivate);
  }}
/>

<ConfirmDialog
  open={pendingDevice !== null}
  title="Reset perangkat?"
  message={pendingDevice ? `Putuskan perangkat yang terdaftar untuk ${pendingDevice.name}? Pemiliknya harus masuk ulang di perangkat baru. Gunakan ini bila perangkatnya hilang.` : ""}
  confirmLabel="Reset perangkat"
  variant="destructive"
  {busy}
  onconfirm={() => {
    if (pendingDevice) return executeDeviceReset(pendingDevice);
  }}
/>
