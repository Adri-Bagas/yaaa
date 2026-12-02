<script lang="ts">
  import Icon from "./Icon.svelte";

  // Slide to check in. Tapping the knob also works, as the alternative to dragging (HE-01).
  // `onCheckIn` returns true on success; on failure the knob slides back.
  // busyLabel: shown while onCheckIn runs (e.g. reading GPS first)
  let { label, onCheckIn, busyLabel = "Mencatat…" }: { label: string; onCheckIn: () => Promise<boolean>; busyLabel?: string } = $props();

  const KNOB = 52;
  let track = $state<HTMLDivElement>();
  let offset = $state(0);
  let dragging = $state(false);
  let submitting = $state(false);
  let dragStart = 0;
  let dragged = false;
  const maxOffset = () => (track ? track.clientWidth - KNOB - 8 : 0);

  async function submit() {
    if (submitting) return;
    submitting = true;
    offset = maxOffset();
    const ok = await onCheckIn();
    submitting = false;
    if (!ok) offset = 0;
  }

  function onDown(e: PointerEvent) {
    dragging = true;
    dragged = false;
    dragStart = e.clientX - offset;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  }
  function onMove(e: PointerEvent) {
    if (!dragging) return;
    const next = Math.min(Math.max(e.clientX - dragStart, 0), maxOffset());
    if (Math.abs(next - offset) > 2) dragged = true;
    offset = next;
  }
  function onUp() {
    if (!dragging) return;
    dragging = false;
    if (dragged && offset >= maxOffset() * 0.9) submit();
    else if (dragged) offset = 0;
  }
  function onClick() {
    if (!dragged) submit();
  }
</script>

<div>
  <div bind:this={track} class="relative h-[60px] overflow-hidden rounded-full border border-rule bg-sunken">
    <span class="absolute inset-y-0 left-0 rounded-full bg-present-soft" style="width: {offset + KNOB + 8}px"></span>
    <p aria-live="polite" class="absolute inset-0 flex items-center justify-center pl-12 text-[15px] font-semibold text-ink-2">
      {submitting ? busyLabel : label}
    </p>
    <button
      type="button"
      aria-label="{label} sekarang"
      disabled={submitting}
      class="absolute top-1 left-1 flex size-[52px] touch-none items-center justify-center rounded-full bg-action text-action-ink hover:bg-action-hover {dragging ? '' : 'transition-transform duration-200 ease-[var(--ease-out)]'}"
      style="transform: translateX({offset}px)"
      onpointerdown={onDown}
      onpointermove={onMove}
      onpointerup={onUp}
      onpointercancel={onUp}
      onclick={onClick}
    >
      <Icon name="slide" size={22} />
    </button>
  </div>
  <p class="mt-2 text-[13px] text-ink-3">Geser sampai ujung, atau ketuk tombolnya sekali</p>
</div>
