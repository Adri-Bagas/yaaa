<script lang="ts">
  import { page } from "$app/state";
  import { comms } from "$lib/comms.svelte";
  import type { NavItem } from "$lib/teacher/nav";

  // Text-only bottom tabs for phones; on desktop the same tabs live in the band (AppHeader)
  let { items }: { items: NavItem[] } = $props();
</script>

<nav aria-label="Menu utama" class="fixed inset-x-0 bottom-0 z-10 border-t border-rule bg-raised pb-[var(--safe-bottom)] lg:hidden">
  <div class="mx-auto flex max-w-[430px]">
    {#each items as item (item.href)}
      {@const active = item.match(page.url.pathname)}
      <a
        href={item.href}
        aria-current={active ? "page" : undefined}
        class="relative flex h-14 flex-1 items-center justify-center text-[13px] font-semibold transition-colors {active ? 'text-ink' : 'text-ink-2 hover:text-ink'}"
      >
        {#if active}<span class="absolute top-0 h-[3px] w-8 rounded-b-sm bg-action"></span>{/if}
        <span class="inline-flex items-center gap-1">
          {item.label}
          {#if item.href === "/pesan" && comms.unreadCount > 0}
            <span class="rounded-full bg-absent px-1.5 py-0.5 text-[10px] leading-none font-bold text-white tabular-nums">
              {comms.unreadCount > 99 ? "99+" : comms.unreadCount}
            </span>
          {/if}
        </span>
      </a>
    {/each}
  </div>
</nav>
