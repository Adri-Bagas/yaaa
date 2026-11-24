<script lang="ts">
  import { page } from "$app/state";
  import { api } from "$lib/api";
  import { STATUS_LABEL } from "$lib/attendance";
  import { handleError } from "$lib/auth";
  import { requireRole } from "$lib/roles";
  import { fullDate, type DayGrid } from "$lib/teacher";
  import { teacherNav } from "$lib/teacher/nav";
  import { hhmm, subjectTone } from "$lib/time";
  import AppHeader from "$lib/ui/AppHeader.svelte";
  import AppNav from "$lib/ui/AppNav.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import { alert, empty } from "$lib/ui/form";

  // One day of the kelas: students down, lessons across, a status mark in every cell
  const nav = teacherNav();
  const date = $derived(page.params.date ?? "");
  const groupId = $derived(page.url.searchParams.get("kelas") ?? "");
  let grid = $state<DayGrid | null>(null);
  let error = $state("");

  $effect(() => {
    if (!requireRole("homeroom")) return;
    api<DayGrid>(`/homeroom/groups/${groupId}/days/${date}`)
      .then((g) => (grid = g))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head><title>Rekap harian · HadirKu Guru</title></svelte:head>

<AppHeader back {nav} title={grid ? `Kelas ${grid.group.name}` : "Rekap harian"} sub={date ? fullDate(date) : ""} />

<main class="mx-auto max-w-[430px] pb-24 lg:max-w-[1280px] lg:px-8 lg:pb-12">
  {#if error}
    <p role="alert" class="m-5 {alert}">{error}</p>
  {:else if !grid}
    <p class="p-5 text-sm text-ink-2">Memuat…</p>
  {:else if grid.lessons.length === 0}
    <p class="m-5 {empty}">Tidak ada pelajaran di tanggal ini</p>
  {:else}
    <p class="px-5 pt-4 pb-3 text-[13px] text-ink-3 lg:hidden">Geser tabel ke samping untuk melihat semua jam pelajaran</p>
    <div class="overflow-x-auto border-t border-rule">
      <table class="w-full min-w-max border-collapse text-left text-sm">
        <thead>
          <tr class="border-b border-rule align-bottom">
            <th scope="col" class="sticky left-0 z-[1] min-w-[160px] bg-ground py-3 pl-5 font-semibold text-ink-2">Siswa</th>
            {#each grid.lessons as l (l.id)}
              <th scope="col" class="min-w-[104px] border-l border-rule px-3 py-3 font-semibold">
                <span class="block text-[12px] text-ink-3">ke-{l.period} · {hhmm(l.start_time)}</span>
                <span class="flex items-center gap-1.5"><span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(l.subject)}"></span><span class="max-w-[180px] truncate">{l.subject}</span></span>
              </th>
            {/each}
          </tr>
        </thead>
        <tbody>
          {#each grid.students as s (s.id)}
            <tr class="h-12 border-b border-rule">
              <th scope="row" class="sticky left-0 z-[1] max-w-[200px] bg-ground pl-5 font-semibold"><span class="block truncate" title={s.name}>{s.name}</span></th>
              {#each grid.lessons as l (l.id)}
                {@const st = s.statuses[l.id]}
                <td class="border-l border-rule px-3">
                  {#if st}
                    <span class="inline-flex items-center gap-1.5 text-[13px]"><StatusMark status={st} size={12} />{STATUS_LABEL[st]}</span>
                  {:else}
                    <span class="text-[13px] text-ink-3">Belum ada</span>
                  {/if}
                </td>
              {/each}
            </tr>
          {/each}
        </tbody>
      </table>
    </div>
  {/if}
</main>

<AppNav items={nav} />
