<script lang="ts">
  import { destructive, primary, secondary } from "$lib/ui/form";

  let {
    open = $bindable(false),
    title,
    message,
    confirmLabel = "Konfirmasi",
    cancelLabel = "Batal",
    variant = "default",
    busy = false,
    onconfirm,
  }: {
    open: boolean;
    title: string;
    message: string;
    confirmLabel?: string;
    cancelLabel?: string;
    variant?: "default" | "destructive";
    busy?: boolean;
    onconfirm: () => void | Promise<void>;
  } = $props();

  let dialog = $state<HTMLDialogElement>();
  const titleId = `confirm-title-${Math.random().toString(36).slice(2, 8)}`;

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      dialog.showModal();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  });

  function handleClose() {
    open = false;
  }

  function handleBackdropClick(e: MouseEvent) {
    if (busy || !dialog) return;
    const rect = dialog.getBoundingClientRect();
    const inside =
      e.clientX >= rect.left &&
      e.clientX <= rect.right &&
      e.clientY >= rect.top &&
      e.clientY <= rect.bottom;
    if (!inside) open = false;
  }

  async function confirmAction() {
    await onconfirm();
    open = false;
  }
</script>

<dialog
  bind:this={dialog}
  aria-labelledby={titleId}
  onclose={handleClose}
  onclick={handleBackdropClick}
  class="m-auto w-[calc(100%-2rem)] max-w-md rounded-[var(--radius-card)] border border-rule bg-raised p-0 text-ink shadow-[var(--shadow-modal)] backdrop:bg-black/50 backdrop:backdrop-blur-[2px]"
>
  <div class="max-h-[85dvh] overflow-y-auto p-5 sm:p-6">
    <h1 id={titleId} class="text-lg font-bold text-ink">{title}</h1>
    <p class="mt-2 text-sm leading-relaxed text-ink-2">{message}</p>
    <div class="mt-6 flex flex-col-reverse gap-2.5 sm:flex-row sm:justify-end">
      <!-- svelte-ignore a11y_autofocus -->
      <button
        type="button"
        disabled={busy}
        onclick={() => (open = false)}
        autofocus
        class="{secondary} min-h-11 w-full sm:w-auto"
      >
        {cancelLabel}
      </button>
      <button
        type="button"
        disabled={busy}
        onclick={confirmAction}
        class="{variant === 'destructive' ? destructive : primary} min-h-11 w-full sm:w-auto"
      >
        {busy ? "Memproses…" : confirmLabel}
      </button>
    </div>
  </div>
</dialog>
