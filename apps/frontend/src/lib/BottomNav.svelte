<script lang="ts">
  import { page } from "$app/state";

  // Text-only tabs: a timetable's column heads, not an icon bar
  const items = [
    { href: "/beranda", label: "Hari ini" },
    { href: "/kelas", label: "Jadwal" },
    { href: "/statistik", label: "Rekap" },
    { href: "/profil", label: "Saya" },
  ];
</script>

<nav aria-label="Menu utama" class="fixed inset-x-0 bottom-0 z-10 border-t border-rule bg-raised pb-[env(safe-area-inset-bottom)]">
  <div class="mx-auto flex max-w-[430px]">
    {#each items as item (item.href)}
      {@const active = page.url.pathname.startsWith(item.href)}
      <a
        href={item.href}
        aria-current={active ? "page" : undefined}
        class="relative flex h-14 flex-1 items-center justify-center text-[13px] font-semibold transition-colors {active ? 'text-ink' : 'text-ink-2 hover:text-ink'}"
      >
        {#if active}<span class="absolute top-0 h-[3px] w-8 rounded-b-sm bg-action"></span>{/if}
        {item.label}
      </a>
    {/each}
  </div>
</nav>
