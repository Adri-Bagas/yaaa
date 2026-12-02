<script lang="ts">
  import { goto } from "$app/navigation";
  import { finishOnboarding } from "$lib/onboarding";
  import PageHeader from "$lib/PageHeader.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import WindowStrip from "$lib/ui/WindowStrip.svelte";

  const steps = [
    { title: "Lihat jendela absen", desc: "Garis di bawah tiap pelajaran menunjukkan kapan kamu bisa absen. Padat berarti tepat waktu, arsir berarti terlambat, titik-titik berarti ditutup." },
    { title: "Geser sekali untuk absen", desc: "Saat absen dibuka, geser tombol sampai ujung atau ketuk sekali. Jam yang dicatat adalah jam server sekolah, bukan jam HP-mu." },
    { title: "Izin atau sakit tanpa kertas", desc: "Pilih tanggal, tulis alasan, lampirkan surat kalau ada. Guru yang menyetujui, hasilnya tercatat di riwayatmu." },
  ];
  const sampleNow = new Date(2026, 0, 5, 7, 6);

  let step = $state(0);

  function done() {
    finishOnboarding();
    goto("/login", { replaceState: true });
  }
</script>

<svelte:head><title>Cara kerja · HadirKu</title></svelte:head>

<PageHeader title="Cara kerja HadirKu" sub="Langkah {step + 1} dari {steps.length}" />

<main class="mx-auto flex min-h-[calc(100dvh-88px)] max-w-[430px] flex-col px-5 pt-8 pb-[max(env(safe-area-inset-bottom),32px)]">
  <figure class="rounded-[var(--radius-card)] border border-rule bg-raised p-5" aria-hidden="true">
    {#if step === 0}
      <p class="font-bold">Matematika · 07.00–07.40</p>
      <div class="mt-4"><WindowStrip start="07:00" end="07:40" now={sampleNow} size="lg" /></div>
    {:else if step === 1}
      <div class="relative h-[60px] rounded-full border border-rule bg-sunken">
        <span class="absolute inset-y-0 left-0 w-3/4 rounded-full bg-present-soft"></span>
        <span class="absolute top-1 left-[calc(75%-56px)] flex size-[52px] items-center justify-center rounded-full bg-action text-action-ink"><Icon name="slide" size={22} /></span>
      </div>
      <p class="mt-4 flex items-center gap-2 text-sm font-semibold"><StatusMark status="present" /> Tercatat 06.56 · tepat waktu</p>
    {:else}
      <ul class="flex flex-col gap-3 text-sm">
        <li class="flex items-center gap-2"><StatusMark status="excused" /> Izin · acara keluarga · menunggu guru</li>
        <li class="flex items-center gap-2"><StatusMark status="sick" /> Sakit · surat dokter.pdf · disetujui</li>
        <li class="flex items-center gap-2"><StatusMark status="absent" /> Alpa · tidak ada keterangan</li>
      </ul>
    {/if}
  </figure>

  <h1 class="mt-8 text-2xl font-bold">{steps[step].title}</h1>
  <p class="mt-3 text-[15px] leading-relaxed text-ink-2">{steps[step].desc}</p>

  <div class="mt-auto flex flex-col gap-2 pt-10">
    <button
      type="button"
      onclick={() => (step < steps.length - 1 ? step++ : done())}
      class="h-12 rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover"
    >
      {step < steps.length - 1 ? "Lanjut" : "Masuk sekarang"}
    </button>
    {#if step < steps.length - 1}
      <button type="button" onclick={done} class="h-12 rounded-[var(--radius-control)] font-semibold text-ink-2 transition-colors hover:bg-sunken">Lewati</button>
    {/if}
  </div>
</main>
