<script lang="ts">
  import { api, session, type Me } from "$lib/api";
  import { handleError, logout, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import TabHeader from "$lib/ui/TabHeader.svelte";

  let me = $state<Me | null>(null);
  let error = $state("");
  const name = $derived(me?.name ?? session.user?.name ?? "");
  const sub = $derived(
    me?.student
      ? [`NIS ${me.student.local_student_id}`, me.student.study_group && `Kelas ${me.student.study_group}`, `NISN ${me.student.national_student_id}`].filter(Boolean).join(" · ")
      : (me?.email ?? session.user?.email ?? ""),
  );

  const links = [
    { href: "/riwayat", label: "Riwayat presensi" },
    { href: "/izin", label: "Ajukan izin atau sakit" },
    { href: "/pengajuan", label: "Pengajuanmu" },
    { href: "/profil/pengaturan", label: "Pengaturan" },
  ];

  $effect(() => {
    if (!requireLogin()) return;
    api<Me>("/users/me")
      .then((m) => (me = m))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head><title>Saya · HadirKu</title></svelte:head>

<TabHeader title={name} {sub} />

<main class="mx-auto flex max-w-[430px] flex-col gap-6 pt-4 pb-28">
  {#if error}
    <p role="alert" class="mx-5 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {/if}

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

<BottomNav />
