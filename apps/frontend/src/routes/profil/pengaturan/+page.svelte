<script lang="ts">
  import { api, session, type User } from "$lib/api";
  import { handleError, logout } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { buildLabel } from "$lib/runtime";
  import { theme } from "$lib/theme.svelte";
  import { alert, field, primary } from "$lib/ui/form";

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
