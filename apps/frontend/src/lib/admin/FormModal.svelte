<script lang="ts">
  import type { Snippet } from "svelte";
  import Icon from "$lib/ui/Icon.svelte";

  let {
    open = $bindable(false),
    title,
    onclose,
    children,
  }: {
    open: boolean;
    title: string;
    onclose?: () => void;
    children: Snippet;
  } = $props();

  let dialog = $state<HTMLDialogElement>();
  const titleId = `modal-title-${Math.random().toString(36).slice(2, 8)}`;

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      dialog.showModal();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  });

  function closeModal() {
    open = false;
    onclose?.();
  }

  function handleBackdropClick(e: MouseEvent) {
    if (!dialog) return;
    const rect = dialog.getBoundingClientRect();
    const inside =
      e.clientX >= rect.left &&
      e.clientX <= rect.right &&
      e.clientY >= rect.top &&
      e.clientY <= rect.bottom;
    if (!inside) closeModal();
  }
</script>

<dialog
  bind:this={dialog}
  aria-labelledby={titleId}
  onclose={closeModal}
  onclick={handleBackdropClick}
  class="m-auto w-[calc(100%-2rem)] max-w-lg rounded-[var(--radius-card)] border border-rule bg-raised p-0 text-ink shadow-[var(--shadow-modal)] backdrop:bg-black/50 backdrop:backdrop-blur-[2px]"
>
  <div class="flex max-h-[88dvh] flex-col">
    <div class="flex items-center justify-between gap-3 border-b border-rule px-5 py-4">
      <h1 id={titleId} class="truncate text-lg font-bold text-ink">{title}</h1>
      <button
        type="button"
        onclick={closeModal}
        aria-label="Tutup dialog"
        class="flex size-10 shrink-0 items-center justify-center rounded-[var(--radius-control)] text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
      >
        <Icon name="close" size={20} />
      </button>
    </div>
    <div class="overflow-y-auto p-5">
      {@render children()}
    </div>
  </div>
</dialog>
