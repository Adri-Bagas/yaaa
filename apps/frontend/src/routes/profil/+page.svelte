<script lang="ts">
  import { api, session, type Me } from "$lib/api";
  import { handleError, logout, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";

  let me = $state<Me | null>(null);
  let error = $state("");
  const name = $derived(me?.name ?? session.user?.name ?? "");

  $effect(() => {
    if (!requireLogin()) return;
    api<Me>("/users/me")
      .then((m) => (me = m))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-12 pb-24">
    <h1 class="text-2xl font-bold">Profil</h1>

    <section class="flex flex-col items-center gap-1.5 rounded-2xl border border-border bg-background p-5">
      <span class="flex size-[72px] items-center justify-center rounded-full bg-primary-light text-[30px] font-semibold text-primary">
        {name[0]?.toUpperCase() ?? "?"}
      </span>
      <p class="text-[17px] font-bold">{name}</p>
      {#if me?.student}
        <p class="text-xs text-text-secondary">
          NIS {me.student.local_student_id}{me.student.study_group ? ` · Kelas ${me.student.study_group}` : ""}
        </p>
        <p class="text-xs text-text-secondary">NISN {me.student.national_student_id}</p>
      {:else}
        <p class="text-xs text-text-secondary">{me?.email ?? session.user?.email}</p>
      {/if}
    </section>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {/if}

    <nav class="flex flex-col rounded-2xl border border-border bg-background p-1.5">
      <a href="/profil/pengaturan" class="flex items-center gap-3 p-3">
        <span class="flex size-[34px] items-center justify-center rounded-full bg-surface">
          <img src="/icons/settings.svg" alt="" width="19" height="19" />
        </span>
        <span class="flex-1 text-sm font-medium">Pengaturan</span>
        <img src="/icons/chevron-right.svg" alt="" width="16" height="16" />
      </a>
      <button type="button" onclick={logout} class="flex items-center gap-3 p-3 text-left">
        <span class="flex size-[34px] items-center justify-center rounded-full bg-surface">
          <img src="/icons/logout.svg" alt="" width="19" height="19" />
        </span>
        <span class="flex-1 text-sm font-medium text-danger-text">Keluar</span>
        <img src="/icons/chevron-right.svg" alt="" width="16" height="16" />
      </button>
    </nav>
  </main>
</div>

<BottomNav />
