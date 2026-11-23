<script lang="ts">
  import { api, type ClassSummary } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import BottomNav from "$lib/BottomNav.svelte";

  const DAYS = ["Minggu", "Senin", "Selasa", "Rabu", "Kamis", "Jumat", "Sabtu"];

  let classes = $state<ClassSummary[] | null>(null);
  let error = $state("");
  let tab = $state<"upcoming" | "attended">("upcoming");

  // Minutes from now until the class's next weekly meeting starts
  function untilNext(c: ClassSummary) {
    const now = new Date();
    const [h, m] = c.start_time.split(":").map(Number);
    const minutes = ((c.day_of_week - now.getDay() + 7) % 7) * 1440 + h * 60 + m - (now.getHours() * 60 + now.getMinutes());
    return minutes < 0 ? minutes + 7 * 1440 : minutes;
  }

  const shown = $derived(
    tab === "upcoming"
      ? [...(classes ?? [])].sort((a, b) => untilNext(a) - untilNext(b))
      : (classes ?? []).filter((c) => c.last_attended_at),
  );

  const shortDate = (iso: string) => new Date(iso).toLocaleDateString("id-ID", { day: "numeric", month: "short" });

  $effect(() => {
    if (!requireLogin()) return;
    api<ClassSummary[]>("/schedules")
      .then((list) => (classes = list))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-12 pb-24">
    <h1 class="text-2xl font-bold">Kelas Saya</h1>

    <div class="flex gap-2" role="tablist">
      {#each [["upcoming", "Akan Datang"], ["attended", "Sudah Dihadiri"]] as [key, label]}
        <button
          type="button"
          role="tab"
          aria-selected={tab === key}
          onclick={() => (tab = key as typeof tab)}
          class="rounded-full px-3.5 py-[7px] text-[13px] font-medium {tab === key ? 'bg-primary text-white' : 'border border-border bg-surface text-text-secondary'}"
        >
          {label}
        </button>
      {/each}
    </div>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] text-danger-text">{error}</p>
    {:else if classes === null}
      <p class="text-[13px] text-text-secondary">Memuat kelas…</p>
    {:else if shown.length === 0}
      <p class="rounded-2xl border border-border bg-background p-4 text-[13px] text-text-secondary">
        {tab === "upcoming" ? "Belum ada jadwal kelas." : "Belum ada kelas yang dihadiri."}
      </p>
    {:else}
      {#each shown as c (c.id)}
        <a href="/kelas/{c.id}" class="flex flex-col gap-2.5 rounded-2xl border border-border bg-background p-4">
          <span class="flex items-center gap-2.5">
            <span class="flex size-10 shrink-0 items-center justify-center rounded-full bg-primary-light text-[16.8px] font-semibold text-primary">
              {c.subject[0]}
            </span>
            <span class="flex min-w-0 flex-col gap-0.5">
              <span class="truncate text-sm font-semibold">{c.subject}</span>
              <span class="truncate text-[11px] text-text-secondary">
                {#if tab === "upcoming"}
                  {DAYS[c.day_of_week]} · {c.start_time.replace(":", ".")}{c.teacher ? ` · ${c.teacher}` : ""}
                {:else}
                  Terakhir hadir · {shortDate(c.last_attended_at!)}
                {/if}
              </span>
            </span>
          </span>
          <span class="flex items-center gap-2.5">
            <span class="h-2 flex-1 overflow-hidden rounded bg-surface">
              <span class="block h-2 {(c.percent ?? 0) >= 75 ? 'bg-success' : 'bg-warning'}" style="width: {c.percent ?? 0}%"></span>
            </span>
            <span class="text-xs font-semibold">{c.percent === null ? "–" : `${c.percent}%`}</span>
          </span>
        </a>
      {/each}
    {/if}
  </main>
</div>

<BottomNav />
