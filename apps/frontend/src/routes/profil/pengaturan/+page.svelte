<script lang="ts">
  import { logout } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { isDark, setDark } from "$lib/theme";

  let dark = $state(isDark());
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Pengaturan" />

    <section class="flex flex-col rounded-2xl border border-border bg-background p-1.5">
      <label class="flex cursor-pointer items-center gap-3 p-3">
        <span class="flex-1 text-sm font-medium">Mode gelap</span>
        <input
          type="checkbox"
          role="switch"
          bind:checked={dark}
          onchange={() => setDark(dark)}
          class="peer sr-only"
        />
        <span
          class="flex h-[26px] w-11 items-center rounded-full p-[3px] transition-colors peer-focus-visible:outline-2 peer-focus-visible:outline-primary {dark ? 'justify-end bg-primary' : 'bg-border'}"
        >
          <span class="size-5 rounded-full bg-white"></span>
        </span>
      </label>
    </section>

    <section class="flex flex-col rounded-2xl border border-border bg-background p-1.5">
      <p class="p-3 text-sm font-medium">Bahasa · Indonesia</p>
      <p class="p-3 text-sm font-medium">Tentang HadirKu · v1.0</p>
    </section>

    <button type="button" onclick={logout} class="h-[52px] rounded-2xl border-[1.5px] border-primary bg-background text-base font-semibold text-primary">
      Keluar
    </button>
  </main>
</div>
