<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { page } from "$app/state";
  import { session } from "$lib/api";
  import { logout } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import Icon from "$lib/ui/Icon.svelte";

  let { children } = $props();

  // Desktop: sections on the left, the section on the right. Phone: /admin is the section list,
  // each section is its own page with a back button.
  const wide = new MediaQuery("min-width: 1024px");
  const sections = [
    { slug: "tahun-ajaran", label: "Tahun ajaran" },
    { slug: "kelas", label: "Kelas" },
    { slug: "siswa", label: "Siswa" },
    { slug: "guru", label: "Guru" },
    { slug: "mapel", label: "Mata pelajaran" },
    { slug: "ruang", label: "Ruang" },
    { slug: "jadwal", label: "Jadwal" },
    { slug: "akun", label: "Akun" },
  ];
  const current = $derived(sections.find((s) => page.url.pathname.startsWith(`/admin/${s.slug}`)) ?? null);
  const teacher = $derived(session.user?.roles?.includes("teacher") ?? false);
  let allowed = $state(false);

  $effect(() => {
    allowed = requireRole("admin");
  });
</script>

<svelte:head><title>{current?.label ?? "Kelola data sekolah"} · HadirKu TU</title></svelte:head>

<AppHeader back={!!current && !wide.current} title={wide.current || !current ? "Kelola data sekolah" : current.label} sub={session.user?.name}>
  {#snippet aside()}
    <div class="flex items-center gap-1">
      {#if teacher}<a href="/guru" class="inline-flex h-11 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-band-ink hover:bg-white/10">Ke layar guru</a>{/if}
      {#if !current || wide.current}
        <button type="button" onclick={logout} class="inline-flex h-11 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-band-ink hover:bg-white/10">Keluar</button>
      {/if}
    </div>
  {/snippet}
</AppHeader>

{#if allowed}
  <div class="mx-auto max-w-[430px] lg:grid lg:max-w-[1280px] lg:grid-cols-[240px_1fr] lg:items-start lg:px-8">
    <nav aria-label="Bagian data sekolah" class="{current ? 'hidden lg:block' : ''} lg:sticky lg:top-0 lg:border-r lg:border-rule lg:pt-5">
      <ul class="border-t border-rule">
        {#each sections as s (s.slug)}
          {@const active = current?.slug === s.slug}
          <li class="relative border-b border-rule">
            {#if active}<span aria-hidden="true" class="absolute inset-y-0 left-0 w-[3px] bg-action"></span>{/if}
            <a
              href="/admin/{s.slug}"
              aria-current={active ? "page" : undefined}
              class="flex h-14 items-center justify-between px-5 font-semibold transition-colors hover:bg-raised {active ? 'bg-raised' : ''}"
            >
              {s.label}<Icon name="next" size={18} class="text-ink-3 lg:hidden" />
            </a>
          </li>
        {/each}
      </ul>
    </nav>
    <main class="min-w-0 pb-16 lg:pl-8">
      {@render children()}
    </main>
  </div>
{/if}
