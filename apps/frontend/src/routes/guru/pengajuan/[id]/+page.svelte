<script lang="ts">
  import { page } from "$app/state";
  import { requireRole } from "$lib/roles";
  import RequestDetail from "$lib/teacher/RequestDetail.svelte";
  import { teacherNav } from "$lib/teacher/nav";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";

  const nav = teacherNav();
  const id = $derived(Number(page.params.id));
  let allowed = $state(false);

  $effect(() => {
    allowed = requireRole("teacher");
  });
</script>

<svelte:head><title>Rincian pengajuan · HadirKu Guru</title></svelte:head>

<AppHeader back {nav} title="Rincian pengajuan" />

<main class="mx-auto max-w-[430px] pb-24 lg:max-w-[720px] lg:pb-12">
  {#if allowed}
    {#key id}<RequestDetail {id} />{/key}
  {/if}
</main>

<AppNav items={nav} />
