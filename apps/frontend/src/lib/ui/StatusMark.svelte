<script lang="ts">
  import type { Status } from "$lib/attendance";

  // Each status has its own shape so it reads without colour: solid, hatched, outlined, crossed
  let { status, size = 12 }: { status: Status; size?: number } = $props();
</script>

<span
  aria-hidden="true"
  class="relative inline-block shrink-0 rounded-[2px] {status === 'present'
    ? 'bg-present'
    : status === 'late'
      ? 'hatch-late'
      : status === 'absent'
        ? 'border-[1.5px] border-absent'
        : 'border-[1.5px] border-leave'}"
  style="width: {size}px; height: {size}px"
>
  {#if status === "absent"}
    <span class="absolute inset-0 m-auto h-[1.5px] w-[130%] -translate-x-[12%] rotate-45 bg-absent"></span>
  {/if}
</span>
