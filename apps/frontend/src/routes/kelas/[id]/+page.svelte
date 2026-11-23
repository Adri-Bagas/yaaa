<script lang="ts">
  import { page } from "$app/state";
  import { api, type ClassDetail } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";

  const id = Number(page.params.id);
  let detail = $state<ClassDetail | null>(null);
  let error = $state("");

  const date = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { weekday: "long", day: "numeric", month: "short" });

  $effect(() => {
    if (!requireLogin()) return;
    api<ClassDetail>(`/schedules/${id}`)
      .then((d) => (detail = d))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Detail Mata Pelajaran" />

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if !detail}
      <p class="text-[13px] text-text-secondary">Memuat kelas…</p>
    {:else}
      <section class="bg-brand flex flex-col gap-1.5 rounded-[20px] p-[18px] text-white">
        <h2 class="text-lg font-bold">{detail.subject}</h2>
        <p class="text-xs opacity-90">{[detail.teacher, detail.room].filter(Boolean).join(" · ")}</p>
      </section>

      <div class="flex gap-2.5">
        {#each [[detail.meetings, "Pertemuan", ""], [detail.attended, "Hadir", "text-success-text"], [detail.percent === null ? "–" : `${detail.percent}%`, "Persentase", "text-primary"]] as [value, label, tone]}
          <div class="flex flex-1 flex-col gap-0.5 rounded-2xl border border-border bg-background p-3">
            <span class="text-xl font-bold {tone}">{value}</span>
            <span class="text-[11px] text-text-secondary">{label}</span>
          </div>
        {/each}
      </div>

      <h2 class="text-sm font-semibold">Pertemuan terakhir</h2>
      <section class="flex flex-col gap-3 rounded-2xl border border-border bg-background p-4">
        {#each detail.recent as a (a.id)}
          <div class="flex items-center gap-2.5">
            <span class="flex-1 text-[13px] font-medium">{date(a.attendance_date)}</span>
            <span class="rounded-[10px] px-2.5 py-1 text-[11px] font-semibold {STATUS_TONE[a.status]}">{STATUS_LABEL[a.status]}</span>
          </div>
        {:else}
          <p class="text-[13px] text-text-secondary">Belum ada pertemuan.</p>
        {/each}
      </section>

      <a href="/presensi/{detail.id}" class="bg-brand flex h-[52px] items-center justify-center rounded-2xl text-base font-semibold text-white">
        Absen Sekarang
      </a>
      <a href="/riwayat" class="flex h-[52px] items-center justify-center rounded-2xl border-[1.5px] border-primary bg-background text-base font-semibold text-primary">
        Riwayat Presensi
      </a>
      <a href="/izin" class="flex h-[52px] items-center justify-center rounded-2xl border-[1.5px] border-primary bg-background text-base font-semibold text-primary">
        Ajukan Izin / Sakit
      </a>
    {/if}
  </main>
</div>
