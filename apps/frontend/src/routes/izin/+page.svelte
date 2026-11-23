<script lang="ts">
  import { page } from "$app/state";
  import { api } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";

  const MAX_SIZE = 5 * 1024 * 1024;
  const today = new Date().toLocaleDateString("en-CA"); // YYYY-MM-DD in local time

  let kind = $state(page.url.searchParams.get("jenis") === "sakit" ? "sick" : "excused");
  let startDate = $state(today);
  let endDate = $state("");
  let reason = $state("");
  let file = $state<File | null>(null);
  let error = $state("");
  let sent = $state(false);
  let submitting = $state(false);

  $effect(() => {
    requireLogin();
  });

  function pickFile(event: Event) {
    const picked = (event.currentTarget as HTMLInputElement).files?.[0] ?? null;
    error = picked && picked.size > MAX_SIZE ? "Ukuran file maksimal 5 MB." : "";
    file = error ? null : picked;
  }

  async function submit(event: SubmitEvent) {
    event.preventDefault();
    submitting = true;
    error = "";
    const form = new FormData();
    form.set("kind", kind);
    form.set("start_date", startDate);
    if (endDate) form.set("end_date", endDate);
    form.set("reason", reason);
    if (file) form.set("file", file);
    try {
      await api("/attendance-requests", { method: "POST", body: form });
      sent = true;
    } catch (e) {
      handleError(e, (m) => (error = m));
    } finally {
      submitting = false;
    }
  }

  const field = "h-12 w-full rounded-[14px] border border-border bg-background px-4 text-sm placeholder:text-text-secondary focus:outline-2 focus:outline-primary";
</script>

<div class="min-h-dvh bg-surface">
  <main class="mx-auto flex max-w-[430px] flex-col gap-3.5 px-5 pt-10 pb-8">
    <PageHeader title="Ajukan Izin / Sakit" />

    {#if sent}
      <section class="flex flex-col items-center gap-2.5 rounded-2xl border border-border bg-background p-6 text-center" aria-live="polite">
        <span class="flex size-20 items-center justify-center rounded-full bg-success">
          <img src="/icons/check-lg.svg" alt="" width="40" height="40" />
        </span>
        <p class="text-lg font-bold">Pengajuan terkirim</p>
        <p class="text-[13px] text-text-secondary">Pengajuanmu menunggu persetujuan guru.</p>
        <a href="/beranda" class="bg-brand mt-2 flex h-12 w-full items-center justify-center rounded-2xl text-[15px] font-semibold text-white">
          Kembali ke Beranda
        </a>
      </section>
    {:else}
      <form class="flex flex-col gap-3.5" onsubmit={submit}>
        <div class="flex gap-2" role="radiogroup" aria-label="Jenis pengajuan">
          {#each [["excused", "Izin"], ["sick", "Sakit"]] as [value, label]}
            <button
              type="button"
              role="radio"
              aria-checked={kind === value}
              onclick={() => (kind = value)}
              class="rounded-full px-3.5 py-[7px] text-[13px] font-medium {kind === value ? 'bg-primary text-white' : 'border border-border bg-surface text-text-secondary'}"
            >
              {label}
            </button>
          {/each}
        </div>

        <div class="flex gap-2.5">
          <label class="flex flex-1 flex-col gap-1.5">
            <span class="text-[13px] font-medium">Tanggal mulai</span>
            <input type="date" bind:value={startDate} required class={field} />
          </label>
          <label class="flex flex-1 flex-col gap-1.5">
            <span class="text-[13px] font-medium">Sampai <span class="font-normal text-text-secondary">(opsional)</span></span>
            <input type="date" bind:value={endDate} min={startDate} class={field} />
          </label>
        </div>

        <label class="flex flex-col gap-1.5">
          <span class="text-[13px] font-medium">Alasan</span>
          <input type="text" bind:value={reason} required maxlength="500" placeholder="Tulis alasan singkat…" class={field} />
        </label>

        <label class="flex cursor-pointer flex-col items-center justify-center gap-1 rounded-[14px] border border-dashed border-primary p-[18px] focus-within:outline-2 focus-within:outline-primary">
          <input type="file" accept="application/pdf,image/jpeg,image/png" onchange={pickFile} class="sr-only" />
          <span class="flex items-center gap-1.5 text-[13px] font-semibold text-primary">
            <img src="/icons/plus.svg" alt="" width="14" height="14" />
            {file ? file.name : "Unggah surat / bukti"}
          </span>
          <span class="text-[11px] text-text-secondary">PDF, JPG atau PNG, maks. 5 MB</span>
        </label>

        {#if error}
          <p role="alert" class="rounded-[14px] bg-danger-soft p-3 text-[13px] font-medium text-danger-text">{error}</p>
        {/if}

        <button type="submit" disabled={submitting} class="bg-brand h-[52px] rounded-2xl text-base font-semibold text-white disabled:opacity-60">
          {submitting ? "Mengirim…" : "Kirim Pengajuan"}
        </button>
      </form>
    {/if}
  </main>
</div>
