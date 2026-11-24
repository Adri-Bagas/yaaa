<script lang="ts">
  import { api, session, type Me } from "$lib/api";
  import { handleError, logout } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { teacherNav } from "$lib/teacher/nav";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert } from "$lib/ui/form";

  const nav = teacherNav();
  let me = $state<Me | null>(null);
  let error = $state("");

  const sub = $derived(
    me
      ? [me.teacher && `NIP ${me.teacher.employee_number}`, me.teacher?.homeroom_groups.length && `Wali kelas ${me.teacher.homeroom_groups.map((g) => g.name).join(", ")}`]
          .filter(Boolean)
          .join(" · ") || me.email
      : (session.user?.email ?? ""),
  );
  const links = $derived([
    ...(me?.roles.includes("admin") ? [{ href: "/admin", label: "Kelola data sekolah" }] : []),
    { href: "/profil/pengaturan", label: "Pengaturan" },
  ]);

  $effect(() => {
    if (!requireRole("teacher")) return;
    api<Me>("/users/me")
      .then((m) => {
        me = m;
        // Keep the stored roles fresh: a teacher may have become wali kelas since they logged in
        if (session.token) session.save(session.token, { id: m.id, name: m.name, email: m.email, roles: m.roles });
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head><title>Saya · HadirKu Guru</title></svelte:head>

<AppHeader title={me?.name ?? session.user?.name ?? ""} {sub} {nav} />

<main class="mx-auto flex max-w-[430px] flex-col gap-6 pt-4 pb-28 lg:max-w-[640px]">
  {#if error}<p role="alert" class="mx-5 {alert}">{error}</p>{/if}
  <nav aria-label="Akun">
    <ul class="border-t border-rule">
      {#each links as link (link.href)}
        <li class="border-b border-rule">
          <a href={link.href} class="flex h-14 items-center justify-between px-5 font-semibold transition-colors hover:bg-raised">
            {link.label}<Icon name="next" size={18} class="text-ink-3" />
          </a>
        </li>
      {/each}
    </ul>
  </nav>
  <button type="button" onclick={logout} class="mx-5 h-12 rounded-[var(--radius-control)] border border-rule bg-raised font-semibold text-absent-ink transition-colors hover:bg-absent-soft">
    Keluar dari akun
  </button>
</main>

<AppNav items={nav} />
