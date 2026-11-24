<script lang="ts">
  import { STATUS_LABEL, STATUS_TONE, type Status } from "$lib/attendance";
  import StatusMark from "./StatusMark.svelte";

  // Status chip with its shape mark; `null` is "belum absen", a state of its own drawn as an empty dashed chip
  let { status, label }: { status: Status | null; label?: string } = $props();
</script>

{#if status}
  <span class="inline-flex shrink-0 items-center gap-1.5 rounded-[6px] px-2 py-0.5 text-[13px] font-semibold whitespace-nowrap {STATUS_TONE[status]}">
    <StatusMark {status} size={10} />{label ?? STATUS_LABEL[status]}
  </span>
{:else}
  <span class="inline-flex shrink-0 items-center gap-1.5 rounded-[6px] border border-dashed border-ink-3 px-2 py-px text-[13px] font-semibold whitespace-nowrap text-ink-2">
    <span aria-hidden="true" class="size-2.5 rounded-[2px] border border-dashed border-ink-3"></span>{label ?? "Belum absen"}
  </span>
{/if}
