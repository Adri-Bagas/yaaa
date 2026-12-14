<script lang="ts">
  import { api, session, type User } from "$lib/api";
  import { handleError, logout } from "$lib/auth";
  import { comms, commsErrorMessage } from "$lib/comms.svelte";
  import PageHeader from "$lib/PageHeader.svelte";
  import { buildLabel } from "$lib/runtime";
  import { theme } from "$lib/theme.svelte";
  import { alert, field, primary, secondary } from "$lib/ui/form";

  // Profile name: PATCH /users/me accepts the name for a self edit.
  let name = $state(session.user?.name ?? "");
  let nameError = $state("");
  let nameNote = $state("");
  let savingName = $state(false);

  // Password: PATCH /users/:id/password with the current password for a self change.
  let currentPassword = $state("");
  let newPassword = $state("");
  let confirmPassword = $state("");
  let passwordError = $state("");
  let passwordNote = $state("");
  let savingPassword = $state(false);

  // Comms server & notification preferences (Tauri socket layer)
  let tcpAddr = $state("127.0.0.1:9000");
  let udpAddr = $state("127.0.0.1:9001");
  let commsNote = $state("");
  let commsError = $state("");
  let savingComms = $state(false);

  let quietEnabled = $state(false);
  let quietStart = $state("16:00");
  let quietEnd = $state("06:30");
  let teachingDnd = $state(false);
  let savingPrefs = $state(false);

  $effect(() => {
    if (!comms.available) return;
    void comms.getConfig().then((cfg) => {
      tcpAddr = cfg.tcpAddr;
      udpAddr = cfg.udpAddr ?? "";
    });
  });

  $effect(() => {
    if (comms.prefs) {
      quietEnabled = comms.prefs.quiet_enabled === 1;
      quietStart = comms.prefs.quiet_start;
      quietEnd = comms.prefs.quiet_end;
      teachingDnd = comms.prefs.teaching_dnd === 1;
    }
  });

  async function saveCommsAddrs(e: SubmitEvent) {
    e.preventDefault();
    savingComms = true;
    commsError = "";
    commsNote = "";
    try {
      await comms.setServerAddrs(tcpAddr.trim(), udpAddr.trim() || null);
      commsNote = comms.status.connected
        ? `Terhubung ke ${tcpAddr.trim()}`
        : "Alamat disimpan (belum terhubung)";
    } catch (err) {
      commsError = commsErrorMessage(err);
    } finally {
      savingComms = false;
    }
  }

  async function pingComms() {
    commsError = "";
    commsNote = "";
    try {
      const res = await comms.ping();
      commsNote = `Pong diterima (${res.server_time ?? "ok"})`;
    } catch (err) {
      commsError = commsErrorMessage(err);
    }
  }

  async function saveNotifPrefs(e: SubmitEvent) {
    e.preventDefault();
    savingPrefs = true;
    commsError = "";
    commsNote = "";
    try {
      await comms.savePrefs({ quietEnabled, quietStart, quietEnd, teachingDnd });
      commsNote = "Preferensi notifikasi tersimpan";
    } catch (err) {
      commsError = commsErrorMessage(err);
    } finally {
      savingPrefs = false;
    }
  }

  async function saveName(e: SubmitEvent) {
    e.preventDefault();
    savingName = true;
    nameError = "";
    nameNote = "";
    try {
      const reply = await api<{ user: User }>("/users/me", {
        method: "PATCH",
        body: JSON.stringify({ name }),
      });
      session.save(reply.user);
      name = reply.user.name;
      nameNote = "Nama tersimpan";
    } catch (err) {
      handleError(err, (m) => (nameError = m));
    } finally {
      savingName = false;
    }
  }

  async function savePassword(e: SubmitEvent) {
    e.preventDefault();
    passwordError = "";
    passwordNote = "";
    if (newPassword !== confirmPassword) {
      passwordError = "Kata sandi baru dan ulangannya belum sama";
      return;
    }
    const id = session.user?.id;
    if (!id) return;
    savingPassword = true;
    try {
      await api(`/users/${id}/password`, {
        method: "PATCH",
        body: JSON.stringify({ current_password: currentPassword, new_password: newPassword }),
      });
      currentPassword = "";
      newPassword = "";
      confirmPassword = "";
      passwordNote = "Kata sandi diganti";
    } catch (err) {
      // A wrong current password answers 401; show it instead of logging out.
      passwordError = err instanceof Error ? err.message : "Terjadi kesalahan";
    } finally {
      savingPassword = false;
    }
  }
</script>

<svelte:head><title>Pengaturan · HadirKu</title></svelte:head>

<PageHeader title="Pengaturan" />

<main class="mx-auto flex max-w-[430px] flex-col gap-8 pt-4 pb-12">
  <section class="px-5">
    <h2 class="mb-3 text-sm font-semibold text-ink-2">Profil</h2>
    <form class="flex flex-col gap-3" onsubmit={saveName}>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Nama lengkap</span>
        <input bind:value={name} required maxlength="120" autocomplete="name" class={field} />
      </label>
      {#if nameError}<p role="alert" class={alert}>{nameError}</p>{/if}
      {#if nameNote}<p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{nameNote}</p>{/if}
      <button type="submit" disabled={savingName} class="{primary} self-start">{savingName ? "Menyimpan…" : "Simpan nama"}</button>
    </form>
  </section>

  <section class="px-5">
    <h2 class="mb-3 text-sm font-semibold text-ink-2">Kata sandi</h2>
    <form class="flex flex-col gap-3" onsubmit={savePassword}>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Kata sandi sekarang</span>
        <input type="password" bind:value={currentPassword} required autocomplete="current-password" class={field} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Kata sandi baru</span>
        <input type="password" bind:value={newPassword} required minlength="8" autocomplete="new-password" class={field} />
        <span class="text-[13px] text-ink-3">Minimal 8 karakter dan berbeda dari yang sekarang</span>
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Ulangi kata sandi baru</span>
        <input type="password" bind:value={confirmPassword} required minlength="8" autocomplete="new-password" class={field} />
      </label>
      {#if passwordError}<p role="alert" class={alert}>{passwordError}</p>{/if}
      {#if passwordNote}<p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{passwordNote}</p>{/if}
      <button type="submit" disabled={savingPassword} class="{primary} self-start">{savingPassword ? "Menyimpan…" : "Ganti kata sandi"}</button>
    </form>
  </section>

  {#if comms.available}
    <section class="px-5">
      <div class="mb-3 flex items-center justify-between gap-2">
        <h2 class="text-sm font-semibold text-ink-2">Komunikasi & Server Pesan</h2>
        <span
          class="rounded-[var(--radius-chip)] px-2 py-0.5 text-[11px] font-semibold {comms.status.connected
            ? 'bg-present-soft text-present-ink'
            : 'bg-sunken text-ink-2'}"
        >
          {comms.status.connected ? "Terhubung" : "Offline"}
        </span>
      </div>

      <form class="flex flex-col gap-3" onsubmit={saveCommsAddrs}>
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Alamat TCP Server (host:port)</span>
          <input
            bind:value={tcpAddr}
            required
            autocorrect="off"
            autocapitalize="none"
            spellcheck={false}
            placeholder="192.168.1.10:9000"
            class={field}
          />
        </label>
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Alamat UDP Opsional (host:port)</span>
          <input
            bind:value={udpAddr}
            autocorrect="off"
            autocapitalize="none"
            spellcheck={false}
            placeholder="192.168.1.10:9001"
            class={field}
          />
        </label>
        <div class="flex flex-wrap gap-2">
          <button type="submit" disabled={savingComms} class={primary}>
            {savingComms ? "Menghubungkan…" : "Simpan & hubungkan"}
          </button>
          <button type="button" disabled={!comms.status.connected} onclick={pingComms} class={secondary}>
            Uji Ping
          </button>
        </div>
      </form>

      {#if comms.status.connected}
        <form class="mt-5 flex flex-col gap-3 border-t border-rule pt-4" onsubmit={saveNotifPrefs}>
          <h3 class="text-sm font-semibold text-ink">Preferensi notifikasi</h3>
          <label class="flex items-center justify-between gap-3 text-sm">
            <span>Mode Mengajar / Jangan Ganggu (DND)</span>
            <input type="checkbox" bind:checked={teachingDnd} class="size-5 accent-action" />
          </label>
          <label class="flex items-center justify-between gap-3 text-sm">
            <span>Jam Tenang Pribadi</span>
            <input type="checkbox" bind:checked={quietEnabled} class="size-5 accent-action" />
          </label>
          {#if quietEnabled}
            <div class="grid grid-cols-2 gap-3">
              <label class="flex flex-col gap-1">
                <span class="text-xs font-semibold text-ink-2">Mulai</span>
                <input type="time" bind:value={quietStart} class={field} />
              </label>
              <label class="flex flex-col gap-1">
                <span class="text-xs font-semibold text-ink-2">Selesai</span>
                <input type="time" bind:value={quietEnd} class={field} />
              </label>
            </div>
          {/if}
          <button type="submit" disabled={savingPrefs} class="{secondary} self-start">
            {savingPrefs ? "Menyimpan…" : "Simpan preferensi"}
          </button>
        </form>
      {/if}

      {#if commsError}<p role="alert" class="mt-3 {alert}">{commsError}</p>{/if}
      {#if commsNote}<p role="status" class="mt-3 rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{commsNote}</p>{/if}
    </section>
  {/if}

  <ul class="border-t border-rule">
    <li class="border-b border-rule">
      <label class="flex h-16 items-center justify-between gap-4 px-5">
        <span>
          <span class="block font-semibold">Mode gelap</span>
          <span class="block text-[13px] text-ink-3">Lebih nyaman di ruangan redup</span>
        </span>
        <input type="checkbox" role="switch" bind:checked={theme.dark} class="peer sr-only" />
        <span
          aria-hidden="true"
          class="flex h-8 w-[52px] shrink-0 items-center rounded-full p-1 transition-colors duration-150 peer-focus-visible:outline-2 peer-focus-visible:outline-offset-2 peer-focus-visible:outline-action {theme.dark ? 'justify-end bg-action' : 'bg-rule'}"
        >
          <span class="size-6 rounded-full bg-raised"></span>
        </span>
      </label>
    </li>
    <li class="flex h-14 items-center justify-between border-b border-rule px-5">
      <span class="font-semibold">Bahasa</span><span class="text-ink-2">Indonesia</span>
    </li>
    <li class="flex h-14 items-center justify-between border-b border-rule px-5">
      <span class="font-semibold">Versi aplikasi</span><span class="text-ink-2">HadirKu 1.0</span>
    </li>
    <li class="flex h-14 items-center justify-between border-b border-rule px-5">
      <span class="font-semibold">Build</span><span class="text-ink-2">{buildLabel()}</span>
    </li>
  </ul>

  <button type="button" onclick={logout} class="mx-5 h-12 rounded-[var(--radius-control)] border border-rule bg-raised font-semibold text-absent-ink transition-colors hover:bg-absent-soft">
    Keluar dari akun
  </button>
</main>
