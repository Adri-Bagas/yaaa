<script lang="ts">
  import WindowStrip from "$lib/ui/WindowStrip.svelte";

  // Example lesson for the illustration: 06.55 against a 07.00 start
  const sampleNow = new Date(2026, 0, 5, 6, 55);
  const rows = [
    { start: "07.00", end: "07.40", subject: "Matematika", tone: "#5e8fc9", open: true },
    { start: "07.40", end: "08.20", subject: "Bahasa Indonesia", tone: "#d9a53b" },
    { start: "08.20", end: "09.00", subject: "IPA", tone: "#6fa877" },
  ];
</script>

<svelte:head><title>HadirKu</title></svelte:head>

<main class="mx-auto flex min-h-dvh max-w-[430px] flex-col">
  <section class="bg-band px-5 pt-[max(env(safe-area-inset-top),24px)] pb-8 text-band-ink">
    <p class="text-lg font-bold">HadirKu</p>
    <h1 class="mt-8 text-[30px] leading-tight font-bold">Absen tiap jam pelajaran, tanpa kertas</h1>
    <p class="mt-3 text-[15px] text-band-ink-2">Jadwalmu tampil seperti di dinding kelas. Saat absen dibuka, cukup geser sekali</p>
  </section>

  <figure class="mx-5 -mt-1 overflow-hidden rounded-b-[var(--radius-card)] border border-t-0 border-rule bg-raised" aria-label="Contoh tampilan jadwal hari ini">
    <ol aria-hidden="true">
      {#each rows as r (r.subject)}
        <li class="grid grid-cols-[60px_1fr] border-b border-rule last:border-b-0">
          <span class="pt-3 pl-4 text-sm font-bold">{r.start}<span class="block font-normal text-ink-3">{r.end}</span></span>
          <span class="border-l border-rule py-3 pr-4 pl-3">
            <span class="flex items-center gap-2 font-bold"><span class="size-2.5 rounded-[2px]" style="background: {r.tone}"></span>{r.subject}</span>
            {#if r.open}
              <span class="mt-3 block"><WindowStrip start="07:00" end="07:40" now={sampleNow} /></span>
            {/if}
          </span>
        </li>
      {/each}
    </ol>
    <figcaption class="border-t border-rule px-4 py-2 text-[13px] text-ink-3">Contoh. Garis merah menandai jam sekarang</figcaption>
  </figure>

  <div class="mt-auto flex flex-col gap-2 px-5 pt-8 pb-[max(env(safe-area-inset-bottom),32px)]">
    <a href="/login" class="flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover">Masuk dengan akun sekolah</a>
    <a href="/tutorial" class="flex h-12 items-center justify-center rounded-[var(--radius-control)] font-semibold text-action transition-colors hover:bg-sunken">Lihat cara kerjanya</a>
  </div>
</main>
