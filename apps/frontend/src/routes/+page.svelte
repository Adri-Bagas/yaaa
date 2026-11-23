<script lang="ts">
  import { goto } from "$app/navigation";
  import { session } from "$lib/api";
  import { onboarded } from "$lib/onboarding";

  // Splash, then on to the right screen
  $effect(() => {
    const timer = setTimeout(() => {
      goto(session.token ? "/beranda" : onboarded() ? "/login" : "/mulai", { replaceState: true });
    }, 1200);
    return () => clearTimeout(timer);
  });
</script>

<main class="relative mx-auto flex min-h-dvh max-w-[430px] flex-col items-center justify-center gap-3.5 overflow-hidden bg-[linear-gradient(105deg,#6366f1_13%,#1e1b4b_86%)]">
  <img src="/icons/splash-decor-1.svg" alt="" width="320" height="320" class="absolute top-[-90px] left-[160px]" />
  <img src="/icons/splash-decor-2.svg" alt="" width="240" height="240" class="absolute top-[70%] left-[-80px]" />
  <img src="/icons/splash-decor-3.svg" alt="" width="120" height="120" class="absolute top-[79%] left-[260px]" />
  <span class="relative mb-2.5 flex size-[104px] items-center justify-center rounded-[30px] bg-white shadow-[0_10px_28px_rgba(26,26,102,0.3)]">
    <img src="/icons/logo-check-lg.svg" alt="" width="52" height="52" />
  </span>
  <h1 class="relative text-4xl font-bold text-white">HadirKu</h1>
  <p class="relative text-sm text-white/85">Presensi sekolah, jadi lebih mudah</p>
  <p class="absolute bottom-10 text-[11px] text-white/60">v1.0</p>
</main>
