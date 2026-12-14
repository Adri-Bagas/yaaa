<script lang="ts">
  import { page } from "$app/state";
  import { comms } from "$lib/comms.svelte";
  import Icon from "$lib/ui/Icon.svelte";

  const items = [
    { href: "/beranda", label: "Hari ini", icon: "home" as const },
    { href: "/kelas", label: "Jadwal", icon: "calendar" as const },
    { href: "/pesan", label: "Pesan", icon: "message" as const },
    { href: "/statistik", label: "Rekap", icon: "chart" as const },
    { href: "/profil", label: "Saya", icon: "user" as const },
  ];
</script>

<nav aria-label="Menu utama" class="fixed inset-x-0 bottom-0 z-10 border-t border-rule bg-raised pb-[var(--safe-bottom)]">
  <div class="mx-auto flex max-w-[430px]">
    {#each items as item (item.href)}
      {@const active = page.url.pathname.startsWith(item.href)}
      <a
        href={item.href}
        aria-current={active ? "page" : undefined}
        class="relative flex h-16 flex-1 flex-col items-center justify-center gap-1 text-[11px] font-semibold transition-colors {active
          ? 'text-action'
          : 'text-ink-3 hover:text-ink'}"
      >
        {#if active}<span aria-hidden="true" class="absolute top-0 h-[3px] w-8 rounded-b-sm bg-action"></span>{/if}
        <span class="relative inline-flex">
          <Icon name={item.icon} size={20} />
          {#if item.href === "/pesan" && comms.unreadCount > 0}
            <span
              class="absolute -top-1.5 -right-2.5 flex min-w-4 items-center justify-center rounded-full bg-absent px-1 text-[10px] leading-4 font-bold text-white tabular-nums"
            >
              {comms.unreadCount > 99 ? "99+" : comms.unreadCount}
            </span>
          {/if}
        </span>
        <span>{item.label}</span>
      </a>
    {/each}
  </div>
</nav>
