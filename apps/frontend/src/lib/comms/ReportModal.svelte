<script lang="ts">
  import { comms, commsErrorMessage, REPORT_CATEGORY_LABEL } from "$lib/comms.svelte";
  import { alert, destructive, field, labelText, secondary } from "$lib/ui/form";
  import Icon from "$lib/ui/Icon.svelte";

  let {
    open = $bindable(false),
    targetKind,
    targetMessageId,
    previewText = "",
    onreported,
  }: {
    open: boolean;
    targetKind: "channel_message" | "thread_message";
    targetMessageId: number;
    previewText?: string;
    onreported?: () => void;
  } = $props();

  const CATEGORIES = Object.entries(REPORT_CATEGORY_LABEL);

  let dialog = $state<HTMLDialogElement>();
  let category = $state("inappropriate_content");
  let note = $state("");
  let busy = $state(false);
  let error = $state("");
  let done = $state(false);

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      category = "inappropriate_content";
      note = "";
      error = "";
      done = false;
      dialog.showModal();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  });

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    if (busy || targetMessageId <= 0) return;
    busy = true;
    error = "";
    try {
      await comms.createReport({
        targetKind,
        targetMessageId,
        category,
        note: note.trim(),
      });
      done = true;
      onreported?.();
    } catch (err) {
      error = commsErrorMessage(err);
    } finally {
      busy = false;
    }
  }

  function closeModal() {
    open = false;
  }
</script>

<dialog
  bind:this={dialog}
  aria-labelledby="report-modal-title"
  onclose={() => (open = false)}
  onclick={(e) => {
    if (e.target === dialog) closeModal();
  }}
  class="m-auto w-[min(calc(100vw-2rem),28rem)] rounded-[var(--radius-card)] border border-rule bg-raised p-0 text-ink shadow-[var(--shadow-modal)] backdrop:bg-black/50"
>
  <div class="flex items-center justify-between border-b border-rule px-5 py-4">
    <h1 id="report-modal-title" class="flex items-center gap-2 text-base font-bold">
      <Icon name="flag" size={18} class="text-absent" />
      <span>Laporkan pesan</span>
    </h1>
    <!-- svelte-ignore a11y_autofocus -->
    <button
      type="button"
      onclick={closeModal}
      autofocus
      aria-label="Tutup dialog laporan"
      class="flex size-11 items-center justify-center rounded-[var(--radius-control)] text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
    >
      <Icon name="close" size={18} />
    </button>
  </div>

  <div class="space-y-4 p-5">
    {#if previewText}
      <p class="line-clamp-3 rounded-[var(--radius-control)] border border-rule bg-sunken px-3 py-2.5 text-xs text-ink-2">
        “{previewText}”
      </p>
    {/if}

    {#if done}
      <p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3.5 text-sm font-semibold text-present-ink">
        Laporan diterima dan akan ditinjau oleh pihak sekolah. Identitas pelapor dijaga kerahasiaannya.
      </p>
      <div class="flex justify-end">
        <button type="button" onclick={closeModal} class={secondary}>Tutup</button>
      </div>
    {:else}
      <form onsubmit={submit} class="space-y-4">
        <fieldset class="space-y-2">
          <legend class={labelText}>Alasan pelaporan</legend>
          <div class="space-y-1.5">
            {#each CATEGORIES as [value, text] (value)}
              <label class="flex min-h-11 cursor-pointer items-center gap-3 rounded-[var(--radius-control)] border border-rule bg-ground px-3 py-2 text-sm font-medium transition-colors has-checked:border-action has-checked:bg-action-soft/45">
                <input
                  type="radio"
                  name="report_category"
                  {value}
                  bind:group={category}
                  class="accent-action"
                />
                <span>{text}</span>
              </label>
            {/each}
          </div>
        </fieldset>

        <div class="flex flex-col gap-1.5">
          <label for="report-note" class={labelText}>Catatan tambahan (opsional)</label>
          <textarea
            id="report-note"
            name="note"
            bind:value={note}
            maxlength="500"
            rows="3"
            placeholder="Jelaskan secara singkat apa yang mengganggu atau tidak aman"
            class="{field} h-auto py-3"
          ></textarea>
        </div>

        {#if error}
          <p role="alert" class={alert}>{error}</p>
        {/if}

        <div class="flex gap-3 pt-1">
          <button type="button" onclick={closeModal} class="{secondary} flex-1">Batal</button>
          <button type="submit" disabled={busy} class="{destructive} flex-1">
            {busy ? "Mengirim…" : "Kirim laporan"}
          </button>
        </div>
      </form>
    {/if}
  </div>
</dialog>

<style>
  dialog:modal {
    overscroll-behavior: contain;
  }
  dialog::backdrop {
    overflow: hidden;
    overscroll-behavior: contain;
  }
</style>
