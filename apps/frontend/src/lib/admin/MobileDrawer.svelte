<script lang="ts">
  import { page } from "$app/state";
  import { ADMIN_NAV_GROUPS, findAdminNav, type AdminNavGroup } from "$lib/admin/nav";
  import Icon from "$lib/ui/Icon.svelte";

  let {
    open = $bindable(false),
    userName = "",
    isTeacher = false,
    groups = ADMIN_NAV_GROUPS,
    onlogout,
  }: {
    open: boolean;
    userName?: string;
    isTeacher?: boolean;
    groups?: AdminNavGroup[];
    onlogout: () => void;
  } = $props();

  let dialog = $state<HTMLDialogElement>();
  let scroller = $state<HTMLDivElement>();
  let sheet = $state<HTMLElement>();

  const current = $derived(findAdminNav(page.url.pathname));

  async function openDrawer() {
    if (!dialog || !scroller || dialog.open) return;
    dialog.showModal();
    if (!CSS.supports("scroll-initial-target", "nearest")) {
      scroller.scrollTo({ left: scroller.offsetWidth, behavior: "instant" });
      await new Promise<void>((resolve) =>
        requestAnimationFrame(() => requestAnimationFrame(() => resolve())),
      );
    }
    scroller.scrollTo({ left: 0, behavior: "auto" });
  }

  function closeDrawer() {
    if (!dialog?.open || !scroller) {
      open = false;
      return;
    }
    scroller.scrollTo({ left: scroller.offsetWidth, behavior: "auto" });
  }

  $effect(() => {
    if (open) {
      openDrawer();
    } else if (dialog?.open) {
      closeDrawer();
    }
  });

  $effect(() => {
    if (!dialog || !scroller || !sheet) return;

    const threshold = 1 / Math.max(window.innerWidth, 1);
    const observer = new IntersectionObserver(
      (entries) => {
        const entry = entries.at(-1);
        if (!entry) return;
        if (entry.intersectionRatio < threshold && dialog?.open) {
          dialog.close();
          open = false;
        }
      },
      { root: dialog, threshold: [threshold, 1] },
    );
    observer.observe(sheet);

    let onScroll: (() => void) | undefined;
    if (!CSS.supports("animation-timeline: scroll()")) {
      onScroll = () => {
        if (!dialog || !scroller || !sheet) return;
        const width = sheet.offsetWidth || 1;
        const ratio = Math.max(0, Math.min(1, 1 - scroller.scrollLeft / width));
        dialog.style.setProperty("--drawer-backdrop", String(ratio));
      };
      scroller.addEventListener("scroll", onScroll, { passive: true });
    }

    return () => {
      observer.disconnect();
      if (onScroll && scroller) scroller.removeEventListener("scroll", onScroll);
    };
  });

  function handleDialogClick(e: MouseEvent) {
    if (sheet && !sheet.contains(e.target as Node)) {
      closeDrawer();
    }
  }

  function handleCancel(e: Event) {
    if (e.cancelable) {
      e.preventDefault();
      closeDrawer();
    } else {
      open = false;
    }
  }

  function handleNavClick() {
    open = false;
  }
</script>

<dialog
  bind:this={dialog}
  id="admin-mobile-drawer"
  aria-label="Menu navigasi admin"
  onclick={handleDialogClick}
  oncancel={handleCancel}
  onclose={() => (open = false)}
  class="drawer-dialog"
>
  <div bind:this={scroller} class="drawer-scroller">
    <nav
      bind:this={sheet}
      aria-label="Menu admin"
      class="drawer-sheet flex flex-col border-r border-rule bg-raised text-ink shadow-[var(--shadow-modal)]"
    >
      <div class="flex items-center justify-between bg-band px-4 pt-[calc(var(--safe-top)+12px)] pb-3 text-band-ink">
        <div class="min-w-0">
          <div class="flex items-center gap-2">
            <span class="text-base font-bold tracking-tight">HadirKu</span>
            <span class="rounded-[var(--radius-chip)] bg-white/15 px-2 py-0.5 text-[11px] font-semibold">TU</span>
          </div>
          {#if userName}
            <p class="mt-0.5 truncate text-xs text-band-ink-2">{userName}</p>
          {/if}
        </div>
        <!-- svelte-ignore a11y_autofocus -->
        <button
          type="button"
          onclick={closeDrawer}
          aria-label="Tutup menu"
          autofocus
          class="flex size-11 shrink-0 items-center justify-center rounded-[var(--radius-control)] text-band-ink transition-colors hover:bg-white/15"
        >
          <Icon name="close" size={20} />
        </button>
      </div>

      <div class="flex-1 overflow-y-auto px-3 py-4">
        <div class="space-y-5">
          {#each groups as group (group.heading)}
            <div>
              <h2 class="px-3 pb-1.5 text-[11px] font-semibold tracking-wider text-ink-3 uppercase">
                {group.heading}
              </h2>
              <ul class="space-y-1">
                {#each group.items as item (item.href)}
                  {@const active = current.href === item.href}
                  <li>
                    <a
                      href={item.href}
                      onclick={handleNavClick}
                      aria-current={active ? "page" : undefined}
                      class="relative flex min-h-11 items-center gap-3 rounded-[var(--radius-control)] px-3 py-2 text-sm font-semibold transition-colors {active
                        ? 'bg-action-soft text-action'
                        : 'text-ink-2 hover:bg-sunken hover:text-ink'}"
                    >
                      {#if active}
                        <span aria-hidden="true" class="absolute inset-y-2 left-0 w-[3px] rounded-r-full bg-action"></span>
                      {/if}
                      <Icon name={item.icon} size={18} class="shrink-0" />
                      <span class="truncate">{item.label}</span>
                    </a>
                  </li>
                {/each}
              </ul>
            </div>
          {/each}
        </div>
      </div>

      <div class="border-t border-rule p-3 pb-[calc(var(--safe-bottom)+12px)] space-y-1.5">
        {#if isTeacher}
          <a
            href="/guru"
            onclick={handleNavClick}
            class="flex min-h-11 items-center gap-3 rounded-[var(--radius-control)] px-3 text-sm font-semibold text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
          >
            <Icon name="teacher" size={18} class="shrink-0" />
            <span>Ke layar guru</span>
          </a>
        {/if}
        <button
          type="button"
          onclick={() => {
            open = false;
            onlogout();
          }}
          class="flex min-h-11 w-full items-center gap-3 rounded-[var(--radius-control)] px-3 text-left text-sm font-semibold text-absent-ink transition-colors hover:bg-absent-soft"
        >
          <Icon name="logout" size={18} class="shrink-0" />
          <span>Keluar</span>
        </button>
      </div>
    </nav>
  </div>
</dialog>

<style>
  .drawer-dialog {
    --drawer-width: min(20rem, 82dvw, 100dvw - 24px);
    --drawer-backdrop: 0;
    inset: 0;
    width: auto;
    height: auto;
    max-width: none;
    max-height: none;
    margin: 0;
    padding: 0;
    background: transparent;
    border: 0;
    overflow: visible;
  }

  .drawer-dialog::backdrop {
    background: #000;
    opacity: calc(var(--drawer-backdrop) * 0.5);
  }

  .drawer-scroller {
    position: relative;
    display: grid;
    grid-template-columns: var(--drawer-width) 100%;
    overflow-x: scroll;
    overscroll-behavior: none;
    scrollbar-width: none;
    scroll-snap-type: x mandatory;
  }

  @media (prefers-reduced-motion: no-preference) {
    .drawer-scroller {
      scroll-behavior: smooth;
    }
  }

  .drawer-scroller::after {
    content: "";
    scroll-snap-align: end;
    scroll-initial-target: nearest;
  }

  .drawer-sheet {
    height: 100svh;
    scroll-snap-align: start;
    scrollbar-width: none;
  }

  @supports (animation-timeline: scroll()) {
    .drawer-dialog {
      timeline-scope: --drawer-fade;
      animation: fade-drawer-backdrop linear both;
      animation-timeline: --drawer-fade;
    }

    .drawer-scroller {
      scroll-timeline: --drawer-fade x;
    }

    @property --drawer-backdrop {
      syntax: "<number>";
      inherits: true;
      initial-value: 0;
    }

    @keyframes fade-drawer-backdrop {
      0% {
        --drawer-backdrop: 1;
      }
      100% {
        --drawer-backdrop: 0;
      }
    }
  }
</style>
