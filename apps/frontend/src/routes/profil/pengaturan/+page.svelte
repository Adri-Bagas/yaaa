<script lang="ts">
  import { logout } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { isDark, setDark } from "$lib/theme";

  let dark = $state(isDark());
</script>

<svelte:head><title>Pengaturan · HadirKu</title></svelte:head>

<PageHeader title="Pengaturan" />

<main class="mx-auto flex max-w-[430px] flex-col gap-6 pt-4 pb-12">
  <ul class="border-t border-rule">
    <li class="border-b border-rule">
      <label class="flex h-16 items-center justify-between gap-4 px-5">
        <span>
          <span class="block font-semibold">Mode gelap</span>
          <span class="block text-[13px] text-ink-3">Lebih nyaman di ruangan redup</span>
        </span>
        <input type="checkbox" role="switch" bind:checked={dark} onchange={() => setDark(dark)} class="peer sr-only" />
        <span
          aria-hidden="true"
          class="flex h-8 w-[52px] shrink-0 items-center rounded-full p-1 transition-colors duration-150 peer-focus-visible:outline-2 peer-focus-visible:outline-offset-2 peer-focus-visible:outline-action {dark ? 'justify-end bg-action' : 'bg-rule'}"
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
  </ul>

  <button type="button" onclick={logout} class="mx-5 h-12 rounded-[var(--radius-control)] border border-rule bg-raised font-semibold text-absent-ink transition-colors hover:bg-absent-soft">
    Keluar dari akun
  </button>
</main>
