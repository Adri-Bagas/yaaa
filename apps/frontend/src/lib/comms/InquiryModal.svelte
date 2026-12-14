<script lang="ts">
  import { comms, commsErrorMessage, INQUIRY_CATEGORY_LABEL } from "$lib/comms.svelte";
  import { alert, field, labelText, primary, secondary } from "$lib/ui/form";
  import Icon from "$lib/ui/Icon.svelte";

  let {
    open = $bindable(false),
    scheduleId,
    subject,
    lessonDate,
    onopened,
  }: {
    open: boolean;
    scheduleId: number;
    subject: string;
    lessonDate: string;
    onopened?: (threadId: number) => void;
  } = $props();

  const CATEGORIES = Object.entries(INQUIRY_CATEGORY_LABEL);

  let dialog = $state<HTMLDialogElement>();
  let reasonCategory = $state("gps_error");
  let note = $state("");
  let file = $state<File | null>(null);
  let busy = $state(false);
  let error = $state("");

  $effect(() => {
    if (!dialog) return;
    if (open && !dialog.open) {
      reasonCategory = "gps_error";
      note = "";
      file = null;
      error = "";
      dialog.showModal();
    } else if (!open && dialog.open) {
      dialog.close();
    }
  });

  function onFileChange(e: Event) {
    const input = e.currentTarget as HTMLInputElement;
    const picked = input.files?.[0] ?? null;
    if (!picked) {
      file = null;
      return;
    }
    if (picked.type !== "image/jpeg" && picked.type !== "image/png") {
      error = "Tangkapan layar hanya mendukung format JPG atau PNG.";
      input.value = "";
      file = null;
      return;
    }
    if (picked.size > 5 * 1024 * 1024) {
      error = "Ukuran gambar maksimal 5 MB.";
      input.value = "";
      file = null;
      return;
    }
    error = "";
    file = picked;
  }

  async function submit(e: SubmitEvent) {
    e.preventDefault();
    if (busy || scheduleId <= 0) return;
    if (reasonCategory === "other" && !note.trim()) {
      error = "Tulis keterangan singkat jika memilih alasan Lainnya.";
      return;
    }
    busy = true;
    error = "";
    try {
      let attachmentId: string | null = null;
      if (file) {
        const att = await comms.uploadFile("lesson_inquiry", 0, file);
        attachmentId = att.id;
      }
      const th = await comms.openLessonInquiry({
        scheduleId,
        lessonDate,
        reasonCategory,
        note: note.trim(),
        attachmentId,
      });
      open = false;
      onopened?.(th.id);
    } catch (err) {
      error = commsErrorMessage(err);
    } finally {
      busy = false;
    }
  }
</script>

<dialog
  bind:this={dialog}
  aria-labelledby="inquiry-modal-title"
  onclose={() => (open = false)}
  onclick={(e) => {
    if (e.target === dialog) open = false;
  }}
  class="m-auto w-[min(calc(100vw-2rem),30rem)] rounded-[var(--radius-card)] border border-rule bg-raised p-0 text-ink shadow-[var(--shadow-modal)] backdrop:bg-black/50"
>
  <div class="flex items-center justify-between border-b border-rule px-5 py-4">
    <div class="min-w-0">
      <h1 id="inquiry-modal-title" class="truncate text-base font-bold">Sanggah kehadiran</h1>
      <p class="truncate text-xs text-ink-2">{subject} · {lessonDate}</p>
    </div>
    <!-- svelte-ignore a11y_autofocus -->
    <button
      type="button"
      onclick={() => (open = false)}
      autofocus
      aria-label="Tutup dialog sanggah"
      class="flex size-11 shrink-0 items-center justify-center rounded-[var(--radius-control)] text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
    >
      <Icon name="close" size={18} />
    </button>
  </div>

  <form onsubmit={submit} class="space-y-4 p-5">
    <p class="rounded-[var(--radius-control)] bg-sunken px-3 py-2.5 text-xs text-ink-2">
      Sanggah hanya diteruskan ke guru mata pelajaran terkait dan wali kelas dalam batas 7 hari kalender.
    </p>

    <fieldset class="space-y-2">
      <legend class={labelText}>Kendala yang dialami</legend>
      <div class="space-y-1.5">
        {#each CATEGORIES as [value, text] (value)}
          <label class="flex min-h-11 cursor-pointer items-center gap-3 rounded-[var(--radius-control)] border border-rule bg-ground px-3 py-2 text-sm font-medium transition-colors has-checked:border-action has-checked:bg-action-soft/45">
            <input
              type="radio"
              name="reason_category"
              {value}
              bind:group={reasonCategory}
              class="accent-action"
            />
            <span>{text}</span>
          </label>
        {/each}
      </div>
    </fieldset>

    <div class="flex flex-col gap-1.5">
      <label for="inquiry-note" class={labelText}>
        Keterangan {reasonCategory === "other" ? "(wajib)" : "(opsional)"}
      </label>
      <textarea
        id="inquiry-note"
        name="note"
        bind:value={note}
        maxlength="300"
        required={reasonCategory === "other"}
        rows="3"
        placeholder="Contoh: Saya sudah duduk di ruang X-A tapi GPS menunjuk halaman depan"
        class="{field} h-auto py-3"
      ></textarea>
      <span class="text-right text-[11px] text-ink-3 tabular-nums">{note.length}/300</span>
    </div>

    <div class="flex flex-col gap-1.5">
      <label for="inquiry-file" class={labelText}>Tangkapan layar bukti (opsional, JPG/PNG maks 5 MB)</label>
      <input
        id="inquiry-file"
        name="screenshot"
        type="file"
        accept="image/jpeg,image/png"
        onchange={onFileChange}
        class="block w-full rounded-[var(--radius-control)] border border-rule bg-ground px-3 py-2.5 text-sm text-ink file:mr-3 file:rounded-[6px] file:border-0 file:bg-sunken file:px-3 file:py-1.5 file:text-xs file:font-semibold file:text-ink"
      />
    </div>

    {#if error}
      <p role="alert" class={alert}>{error}</p>
    {/if}

    <div class="flex gap-3 pt-1">
      <button type="button" onclick={() => (open = false)} class="{secondary} flex-1">Batal</button>
      <button type="submit" disabled={busy} class="{primary} flex-1">
        {busy ? "Mengirim…" : "Kirim sanggah"}
      </button>
    </div>
  </form>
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
