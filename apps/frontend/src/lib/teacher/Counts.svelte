<script lang="ts">
  import type { Counts } from "$lib/teacher";
  import StatusMark from "$lib/ui/StatusMark.svelte";

  // One line of live counts, each with its status shape so the line reads without colour
  let { counts, over = false }: { counts: Counts; over?: boolean } = $props();
  const leave = $derived(counts.excused + counts.sick);
</script>

<p class="flex flex-wrap items-center gap-x-3 gap-y-1 text-[13px] text-ink-2">
  <span class="inline-flex items-center gap-1.5"><StatusMark status="present" size={10} /><b class="font-semibold text-ink">{counts.present}</b> hadir</span>
  <span class="inline-flex items-center gap-1.5"><StatusMark status="late" size={10} /><b class="font-semibold text-ink">{counts.late}</b> terlambat</span>
  <span class="inline-flex items-center gap-1.5"><StatusMark status="excused" size={10} /><b class="font-semibold text-ink">{leave}</b> izin/sakit</span>
  {#if counts.absent || over}
    <span class="inline-flex items-center gap-1.5"><StatusMark status="absent" size={10} /><b class="font-semibold text-ink">{counts.absent}</b> alpa</span>
  {/if}
  {#if counts.none || !over}
    <span class="inline-flex items-center gap-1.5"><span aria-hidden="true" class="size-2.5 rounded-[2px] border border-dashed border-ink-3"></span><b class="font-semibold text-ink">{counts.none}</b> belum absen</span>
  {/if}
</p>
