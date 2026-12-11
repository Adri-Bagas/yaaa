<script lang="ts">
  import { goto } from "$app/navigation";
  import { session } from "$lib/api";
  import { onboarding } from "$lib/onboarding";
  import { homeFor } from "$lib/roles";

  // Brief splash, then on to the right screen
  $effect(() => {
    const timer = setTimeout(() => {
      goto(session.signedIn ? homeFor(session.user?.roles) : onboarding.done ? "/login" : "/mulai", { replaceState: true });
    }, 900);
    return () => clearTimeout(timer);
  });
</script>

<svelte:head><title>HadirKu</title></svelte:head>

<main class="flex min-h-dvh flex-col items-center justify-center bg-band px-6 text-band-ink">
  <h1 class="text-[40px] leading-none font-bold tracking-tight">HadirKu</h1>
  <p class="mt-3 text-[15px] text-band-ink-2">Presensi per jam pelajaran</p>
</main>
