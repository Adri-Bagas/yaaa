<script lang="ts">
  import type { Snippet } from "svelte";
  import { page } from "$app/state";
  import { comms } from "$lib/comms.svelte";
  import type { NavItem } from "$lib/teacher/nav";
  import Icon from "./Icon.svelte";

  // Band header for teacher and admin screens. Phone: the same band as the student tabs (or a sub-page band with
  // a back button). Desktop (lg): the band runs full width with the tabs as a text row on the right.
  let {
    title,
    sub,
    nav = [],
    back = false,
    wide = true,
    children,
    aside,
  }: { title: string; sub?: string; nav?: NavItem[]; back?: boolean; wide?: boolean; children?: Snippet; aside?: Snippet } = $props();
</script>

<header class="bg-band text-band-ink {back ? 'px-2 pt-[calc(var(--safe-top)+12px)] pb-4 lg:px-8' : 'px-5 pt-[calc(var(--safe-top)+20px)] pb-5 lg:px-8'}">
  <div class="mx-auto w-full {back ? 'max-w-[430px]' : 'max-w-[390px]'} {wide ? 'lg:max-w-[1280px]' : ''}">
    {#if nav.length}
      <nav aria-label="Menu utama" class="-mt-2 mb-3 hidden items-center justify-between gap-6 border-b border-white/15 pb-2 lg:flex">
        <span class="text-[15px] font-bold">HadirKu</span>
        <ul class="flex gap-1">
          {#each nav as item (item.href)}
            {@const active = item.match(page.url.pathname)}
            <li>
              <a
                href={item.href}
                aria-current={active ? "page" : undefined}
                class="relative flex h-11 items-center gap-1.5 px-4 text-[13px] font-semibold transition-colors {active ? 'text-band-ink' : 'text-band-ink-2 hover:text-band-ink'}"
              >
                {item.label}
                {#if item.href === "/pesan" && comms.unreadCount > 0}
                  <span class="rounded-full bg-absent px-1.5 py-0.5 text-[10px] leading-none font-bold text-white tabular-nums">
                    {comms.unreadCount > 99 ? "99+" : comms.unreadCount}
                  </span>
                {/if}
                {#if active}<span class="absolute inset-x-4 bottom-0 h-[3px] rounded-t-sm bg-band-ink"></span>{/if}
              </a>
            </li>
          {/each}
        </ul>
      </nav>
    {/if}
    <div class="flex items-start justify-between gap-4">
      <div class="flex min-w-0 items-center gap-1">
        {#if back}
          <button
            type="button"
            aria-label="Kembali"
            onclick={() => history.back()}
            class="flex size-12 shrink-0 items-center justify-center rounded-full transition-colors hover:bg-white/10 lg:-ml-3"
          >
            <Icon name="back" size={22} />
          </button>
        {/if}
        <div class="min-w-0">
          <h1 class="{back ? 'truncate text-lg' : 'text-[22px]'} font-bold">{title}</h1>
          {#if sub}<p class="mt-1 text-sm text-band-ink-2 {back ? 'truncate text-[13px] mt-0' : ''}">{sub}</p>{/if}
        </div>
      </div>
      {#if aside}<div class="shrink-0">{@render aside()}</div>{/if}
    </div>
    {#if children}<div class="mt-4 {back ? 'px-3 lg:px-0' : ''}">{@render children()}</div>{/if}
  </div>
</header>
