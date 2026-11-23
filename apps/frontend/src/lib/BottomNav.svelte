<script lang="ts">
  import { page } from "$app/state";

  const items = [
    { href: "/beranda", label: "Beranda", icon: "nav-beranda" },
    { href: "/kelas", label: "Kelas", icon: "nav-kelas" },
    { href: "/statistik", label: "Statistik", icon: "nav-statistik" },
    { href: "/profil", label: "Profil", icon: "nav-profil" },
  ];
  // Icons that have a "-active" (indigo) variant in static/icons
  const hasActive = new Set(["nav-beranda", "nav-kelas", "nav-statistik", "nav-profil"]);
</script>

<nav class="fixed inset-x-0 bottom-0 mx-auto flex h-[72px] max-w-[430px] border-t border-border bg-background pt-2.5 pb-3.5">
  {#each items as item}
    {@const active = page.url.pathname.startsWith(item.href)}
    <a
      href={item.href}
      aria-current={active ? "page" : undefined}
      class="flex flex-1 flex-col items-center gap-1 text-[11px] font-medium {active ? 'text-primary' : 'text-nav-inactive'}"
    >
      <img src="/icons/{item.icon}{active && hasActive.has(item.icon) ? '-active' : ''}.svg" alt="" width="22" height="22" />
      {item.label}
    </a>
  {/each}
</nav>
