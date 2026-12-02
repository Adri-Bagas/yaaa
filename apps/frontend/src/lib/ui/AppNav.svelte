<script lang="ts">
  import { page } from "$app/state";
  import type { NavItem } from "$lib/teacher/nav";

  // Text-only bottom tabs for phones; on desktop the same tabs live in the band (AppHeader)
  let { items }: { items: NavItem[] } = $props();
</script>

<nav aria-label="Menu utama" class="fixed inset-x-0 bottom-0 z-10 border-t border-rule bg-raised pb-[env(safe-area-inset-bottom)] lg:hidden">
  <div class="mx-auto flex max-w-[430px]">
    {#each items as item (item.href)}
      {@const active = item.match(page.url.pathname)}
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
