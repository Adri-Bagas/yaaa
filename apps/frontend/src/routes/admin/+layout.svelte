<script lang="ts">
  import { page } from "$app/state";
  import { goto } from "$app/navigation";
  import { adminNavFor, findAdminNav } from "$lib/admin/nav";
  import MobileDrawer from "$lib/admin/MobileDrawer.svelte";
  import { session } from "$lib/api";
  import { logout } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { theme } from "$lib/theme.svelte";
  import Icon from "$lib/ui/Icon.svelte";

  let { children } = $props();

  let allowed = $state(false);
  let drawerOpen = $state(false);
  let collapsed = $state(false);

  const current = $derived(findAdminNav(page.url.pathname));
  const isTeacher = $derived(session.user?.roles?.includes("teacher") ?? false);
  const canManageAccounts = $derived(session.user?.roles?.includes("admin") ?? false);
  const navGroups = $derived(adminNavFor(canManageAccounts));

  $effect(() => {
    allowed = requireRole("admin", "staff");
  });

  // Staff can open every TU section except account management; a typed URL
  // must not leak the accounts page.
  $effect(() => {
    if (allowed && !canManageAccounts && page.url.pathname.startsWith("/admin/akun")) {
      goto("/admin", { replaceState: true });
    }
  });

  $effect(() => {
    try {
      collapsed = localStorage.getItem("admin_sidebar_collapsed") === "1";
    } catch {
      // Storage blocked: default expanded
    }
  });

  function toggleSidebar() {
    collapsed = !collapsed;
    try {
      localStorage.setItem("admin_sidebar_collapsed", collapsed ? "1" : "0");
    } catch {
      // Ignore storage failure
    }
  }
</script>

<svelte:head>
  <title>{current.label} · HadirKu TU</title>
</svelte:head>

{#if allowed}
  <div class="min-h-dvh bg-ground text-ink lg:flex">
    <!-- Desktop Persistent Sidebar -->
    <aside
      class="hidden lg:sticky lg:top-0 lg:flex lg:h-dvh lg:shrink-0 lg:flex-col lg:border-r lg:border-rule lg:bg-raised lg:transition-[width] lg:duration-200 {collapsed
        ? 'lg:w-[76px]'
        : 'lg:w-64'}"
    >
      <div class="flex h-16 items-center justify-between bg-band px-3 text-band-ink">
        {#if !collapsed}
          <a href="/admin" class="flex min-w-0 items-center gap-2 px-1">
            <span class="truncate text-base font-bold tracking-tight">HadirKu</span>
            <span class="rounded-[var(--radius-chip)] bg-white/15 px-2 py-0.5 text-[11px] font-semibold">TU</span>
          </a>
        {/if}
        <button
          type="button"
          onclick={toggleSidebar}
          aria-label={collapsed ? "Perluas sidebar" : "Ciutkan sidebar"}
          title={collapsed ? "Perluas sidebar" : "Ciutkan sidebar"}
          class="flex size-10 shrink-0 items-center justify-center rounded-[var(--radius-control)] text-band-ink transition-colors hover:bg-white/15 {collapsed
            ? 'mx-auto'
            : ''}"
        >
          <Icon name="panel-left" size={18} />
        </button>
      </div>

      <nav aria-label="Menu admin" class="flex-1 overflow-y-auto px-2.5 py-4">
        <div class="space-y-5">
          {#each navGroups as group (group.heading)}
            <div>
              {#if !collapsed}
                <h2 class="px-3 pb-1.5 text-[11px] font-semibold tracking-wider text-ink-3 uppercase">
                  {group.heading}
                </h2>
              {/if}
              <ul class="space-y-1">
                {#each group.items as item (item.href)}
                  {@const active = current.href === item.href}
                  <li>
                    <a
                      href={item.href}
                      title={collapsed ? item.label : undefined}
                      aria-current={active ? "page" : undefined}
                      class="relative flex min-h-11 items-center rounded-[var(--radius-control)] text-sm font-semibold transition-colors {collapsed
                        ? 'justify-center px-2'
                        : 'gap-3 px-3'} {active
                        ? 'bg-action-soft text-action'
                        : 'text-ink-2 hover:bg-sunken hover:text-ink'}"
                    >
                      {#if active}
                        <span aria-hidden="true" class="absolute inset-y-2 left-0 w-[3px] rounded-r-full bg-action"></span>
                      {/if}
                      <Icon name={item.icon} size={18} class="shrink-0" />
                      {#if !collapsed}
                        <span class="truncate">{item.label}</span>
                      {/if}
                    </a>
                  </li>
                {/each}
              </ul>
            </div>
          {/each}
        </div>
      </nav>

      <div class="border-t border-rule p-3">
        {#if !collapsed}
          <div class="rounded-[var(--radius-control)] bg-sunken px-3 py-2.5">
            <p class="truncate text-sm font-semibold text-ink">{session.user?.name ?? "Admin TU"}</p>
            <p class="truncate text-xs text-ink-3">{session.user?.email ?? "Tata Usaha"}</p>
          </div>
        {:else}
          <div
            title={session.user?.name ?? "Admin TU"}
            class="mx-auto flex size-10 items-center justify-center rounded-full bg-action-soft text-sm font-bold text-action"
          >
            {(session.user?.name?.[0] ?? "T").toUpperCase()}
          </div>
        {/if}
      </div>
    </aside>

    <!-- Main Column -->
    <div class="flex min-w-0 flex-1 flex-col">
      <!-- Mobile Sticky Top Bar (< lg) -->
      <header class="sticky top-0 z-30 flex items-center justify-between gap-2 bg-band px-3 pt-[var(--safe-top)] text-band-ink shadow-sm lg:hidden">
        <div class="flex min-w-0 items-center gap-1.5 py-1.5">
          <button
            type="button"
            onclick={() => (drawerOpen = true)}
            aria-label="Buka menu"
            aria-expanded={drawerOpen}
            aria-controls="admin-mobile-drawer"
            class="flex size-11 shrink-0 items-center justify-center rounded-[var(--radius-control)] text-band-ink transition-colors hover:bg-white/15"
          >
            <Icon name="menu" size={22} />
          </button>
          <div class="min-w-0">
            <h1 class="truncate text-base font-bold leading-tight">{current.label}</h1>
            <p class="truncate text-[11px] text-band-ink-2">HadirKu TU</p>
          </div>
        </div>
        <div class="flex shrink-0 items-center gap-1 py-1.5">
          <button
            type="button"
            onclick={() => (theme.dark = !theme.dark)}
            aria-label={theme.dark ? "Ganti ke mode terang" : "Ganti ke mode gelap"}
            class="flex size-11 items-center justify-center rounded-[var(--radius-control)] text-band-ink transition-colors hover:bg-white/15"
          >
            <Icon name={theme.dark ? "sun" : "moon"} size={19} />
          </button>
          <button
            type="button"
            onclick={logout}
            aria-label="Keluar"
            class="flex size-11 items-center justify-center rounded-[var(--radius-control)] text-band-ink transition-colors hover:bg-white/15"
          >
            <Icon name="logout" size={19} />
          </button>
        </div>
      </header>

      <!-- Desktop Top Header Bar (lg+) -->
      <header class="sticky top-0 z-20 hidden h-16 items-center justify-between gap-4 border-b border-rule bg-raised/95 px-6 backdrop-blur-sm lg:flex lg:px-8">
        <div class="min-w-0">
          <nav aria-label="Breadcrumb" class="flex items-center gap-1.5 text-xs font-semibold text-ink-3">
            <a href="/admin" class="transition-colors hover:text-ink">Admin</a>
            <span aria-hidden="true">/</span>
            <span class="text-ink-2">{current.label}</span>
          </nav>
          <h1 class="truncate text-lg font-bold leading-tight text-ink">{current.label}</h1>
        </div>
        <div class="flex shrink-0 items-center gap-2">
          {#if isTeacher}
            <a
              href="/guru"
              class="inline-flex min-h-10 items-center gap-2 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-sm font-semibold text-ink transition-colors hover:bg-sunken"
            >
              <Icon name="teacher" size={16} />
              <span>Ke layar guru</span>
            </a>
          {/if}
          <button
            type="button"
            onclick={() => (theme.dark = !theme.dark)}
            aria-label={theme.dark ? "Ganti ke mode terang" : "Ganti ke mode gelap"}
            title={theme.dark ? "Mode terang" : "Mode gelap"}
            class="flex size-10 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-ground text-ink transition-colors hover:bg-sunken"
          >
            <Icon name={theme.dark ? "sun" : "moon"} size={18} />
          </button>
          <button
            type="button"
            onclick={logout}
            class="inline-flex min-h-10 items-center gap-2 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-sm font-semibold text-absent-ink transition-colors hover:bg-absent-soft"
          >
            <Icon name="logout" size={16} />
            <span>Keluar</span>
          </button>
        </div>
      </header>

      <!-- Main Content -->
      <main class="min-w-0 flex-1 pb-16">
        <div class="mx-auto w-full max-w-7xl px-4 py-5 sm:px-6 sm:py-6 lg:px-8">
          {@render children()}
        </div>
      </main>
    </div>
  </div>

  <MobileDrawer
    bind:open={drawerOpen}
    userName={session.user?.name ?? ""}
    {isTeacher}
    groups={navGroups}
    onlogout={logout}
  />
{/if}
