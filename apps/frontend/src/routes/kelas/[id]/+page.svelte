<script lang="ts">
  import { page } from "$app/state";
  import { api, type ClassDetail } from "$lib/api";
  import { STATUS_LABEL, STATUS_TONE } from "$lib/attendance";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import { DAYS, hhmm } from "$lib/time";
  import StatusMark from "$lib/ui/StatusMark.svelte";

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

<svelte:head><title>{detail?.subject ?? "Mata pelajaran"} · HadirKu</title></svelte:head>

<PageHeader
  title={detail?.subject ?? "Mata pelajaran"}
  sub={detail ? `${DAYS[detail.day_of_week]} ${hhmm(detail.start_time)}–${hhmm(detail.end_time)} · ${[detail.teacher, detail.room].filter(Boolean).join(" · ")}` : undefined}
/>

<main class="mx-auto flex max-w-[430px] flex-col gap-6 px-5 pt-6 pb-12">
  {#if error}
    <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
  {:else if !detail}
    <p class="text-sm text-ink-2">Memuat…</p>
  {:else}
    <section aria-label="Ringkasan kehadiran">
      <p class="text-lg leading-snug">
        {#if detail.meetings}
          Hadir di <span class="font-bold">{detail.attended}</span> dari <span class="font-bold">{detail.meetings}</span> pertemuan
          <span class="font-bold">({detail.percent}%)</span>
        {:else}
          Belum ada pertemuan tercatat
        {/if}
      </p>
    </section>

    <section>
      <h2 class="text-sm font-semibold">Pertemuan terakhir</h2>
      <ul class="mt-2 border-t border-rule">
        {#each detail.recent as a (a.id)}
          <li class="flex h-14 items-center justify-between gap-3 border-b border-rule">
            <span class="text-[15px]">{date(a.attendance_date)}</span>
            <span class="inline-flex items-center gap-1.5 rounded-[6px] px-2 py-0.5 text-[13px] font-semibold {STATUS_TONE[a.status]}">
              <StatusMark status={a.status} size={10} />{STATUS_LABEL[a.status]}
            </span>
          </li>
        {:else}
          <li class="py-4 text-sm text-ink-2">Belum ada pertemuan</li>
        {/each}
      </ul>
    </section>

    <div class="flex flex-col gap-2">
      <a href="/presensi/{detail.id}" class="flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover">Buka presensi hari ini</a>
      <div class="flex gap-2">
        <a href="/riwayat" class="flex h-12 flex-1 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised text-sm font-semibold transition-colors hover:bg-sunken">Semua riwayat</a>
        <a href="/izin" class="flex h-12 flex-1 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised text-sm font-semibold transition-colors hover:bg-sunken">Ajukan izin</a>
      </div>
    </div>
  {/if}
</main>
