<script lang="ts">
  import { goto } from "$app/navigation";
  import { finishOnboarding } from "$lib/onboarding";

  const steps = [
    {
      icon: "chevs",
      tone: "bg-primary-soft",
      title: "Geser untuk absen",
      short: "Geser tombol presensi saat sudah berada di kelas.",
      desc: "Saat kelas dimulai, geser tombol presensi ke kanan. Selesai dalam satu gerakan.",
    },
    {
      icon: "chart",
      tone: "bg-success-soft",
      title: "Pantau kehadiranmu",
      short: "Lihat rekap dan statistik kehadiran tiap mata pelajaran.",
      desc: "Grafik dan riwayat menunjukkan kehadiran, izin, dan alpa secara real-time.",
    },
    {
      icon: "file",
      tone: "bg-warning-soft",
      title: "Ajukan izin tanpa kertas",
      short: "Kirim izin atau sakit lengkap dengan lampiran, tanpa kertas.",
      desc: "Pilih tanggal, tulis alasan, lampirkan bukti, lalu kirim ke guru.",
    },
  ];

  // 0 = overview, 1..3 = steps
  let step = $state(0);

  function done() {
    finishOnboarding();
    goto("/login", { replaceState: true });
  }
</script>

<main class="mx-auto flex min-h-dvh max-w-[430px] flex-col bg-background px-6 pt-[52px] pb-12">
  {#if step === 0}
    <div class="flex items-center justify-between">
      <button type="button" aria-label="Kembali" onclick={() => history.back()} class="flex size-10 items-center justify-center rounded-full bg-surface">
        <img src="/icons/back-sm.svg" alt="" width="20" height="20" class="icon-ink" />
      </button>
      <button type="button" onclick={done} class="p-2 text-[13px] font-semibold text-text-secondary">Lewati</button>
    </div>
    <h1 class="mt-4 text-[26px] font-bold">Cara Kerja HadirKu</h1>
    <p class="mt-4 text-sm text-text-secondary">Tiga langkah singkat supaya kamu langsung paham cara memakai aplikasi.</p>
    <ol class="mt-4 flex flex-col gap-4">
      {#each steps as s}
        <li class="flex items-center gap-3.5 rounded-[18px] bg-surface p-4">
          <span class="flex size-[52px] shrink-0 items-center justify-center rounded-2xl {s.tone}">
            <img src="/icons/step-{s.icon}.svg" alt="" width="24" height="24" />
          </span>
          <span class="flex flex-col gap-[3px]">
            <span class="text-[15px] font-semibold">{s.title}</span>
            <span class="text-xs text-text-secondary">{s.short}</span>
          </span>
        </li>
      {/each}
    </ol>
    <button type="button" onclick={() => (step = 1)} class="bg-brand mt-auto h-[52px] rounded-2xl text-[15px] font-semibold text-white shadow-[0_6px_16px_rgba(79,69,229,0.3)]">
      Mulai Tutorial
    </button>
  {:else}
    {@const s = steps[step - 1]}
    <div class="flex h-10 justify-end">
      {#if step < steps.length}
        <button type="button" onclick={done} class="p-2 text-[13px] font-semibold text-text-secondary">Lewati</button>
      {/if}
    </div>
    <div class="relative mx-auto mt-4 size-[300px]">
      <img src="/icons/illus-outer.svg" alt="" width="300" height="300" class="absolute inset-0" />
      <img src="/icons/illus-mid.svg" alt="" width="210" height="210" class="absolute top-[45px] left-[45px]" />
      <span class="bg-brand absolute top-[85px] left-[85px] flex size-[130px] items-center justify-center rounded-full shadow-[0_12px_28px_rgba(79,69,229,0.35)]">
        <img src="/icons/illus-{s.icon}.svg" alt="" width="58" height="58" />
      </span>
    </div>
    <div class="mt-10 flex flex-col gap-2.5 px-2 text-center">
      <h1 class="text-2xl font-bold">{s.title}</h1>
      <p class="text-sm text-text-secondary">{s.desc}</p>
    </div>
    <div class="mt-auto flex justify-center gap-1.5 pt-8" aria-label="Langkah {step} dari {steps.length}">
      {#each steps as _, i}
        <span class="h-2 rounded {i === step - 1 ? 'w-6 bg-primary' : 'w-2 bg-primary-soft'}"></span>
      {/each}
    </div>
    <button
      type="button"
      onclick={() => (step < steps.length ? step++ : done())}
      class="bg-brand mt-16 h-[52px] rounded-2xl text-[15px] font-semibold text-white shadow-[0_6px_16px_rgba(79,69,229,0.3)]"
    >
      {step < steps.length ? "Lanjut" : "Mulai Sekarang"}
    </button>
  {/if}
</main>
