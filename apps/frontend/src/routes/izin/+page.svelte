<script lang="ts">
  import { page } from "$app/state";
  import { api } from "$lib/api";
  import { handleError, requireLogin } from "$lib/auth";
  import PageHeader from "$lib/PageHeader.svelte";
  import Icon from "$lib/ui/Icon.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";

  const MAX_SIZE = 5 * 1024 * 1024;
  const today = new Date().toLocaleDateString("en-CA"); // YYYY-MM-DD in local time

  let kind = $state<"excused" | "sick">(page.url.searchParams.get("jenis") === "sakit" ? "sick" : "excused");
  let startDate = $state(page.url.searchParams.get("tanggal") ?? today);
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
    error = picked && picked.size > MAX_SIZE ? "Ukuran file maksimal 5 MB. Pilih file yang lebih kecil" : "";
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

  const field =
    "h-12 w-full rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-[15px] text-ink placeholder:text-ink-3 focus:border-action focus:outline-none focus-visible:outline-2 focus-visible:outline-action";
</script>

<svelte:head><title>Ajukan izin · HadirKu</title></svelte:head>

<PageHeader title="Ajukan izin atau sakit" sub="Guru akan menyetujui atau menolak pengajuanmu" />

<main class="mx-auto max-w-[430px] px-5 pt-6 pb-12">
  {#if sent}
    <section class="flex flex-col gap-3" aria-live="polite">
      <p class="flex items-center gap-2 text-xl font-bold">
        <span class="flex size-7 items-center justify-center rounded-full bg-present text-white"><Icon name="check" size={18} /></span>
        Pengajuan terkirim
      </p>
      <p class="text-sm text-ink-2">Statusnya masih menunggu persetujuan guru. Hasilnya muncul di Pengajuanmu dan di Riwayat</p>
      <a href="/pengajuan" class="mt-2 flex h-12 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised font-semibold transition-colors hover:bg-sunken">Lihat pengajuanmu</a>
      <a href="/beranda" class="mt-2 flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover">Kembali ke Hari ini</a>
    </section>
  {:else}
    <form class="flex flex-col gap-5" onsubmit={submit}>
      <Segmented
        label="Jenis pengajuan"
        options={[
          { value: "excused", label: "Izin" },
          { value: "sick", label: "Sakit" },
        ]}
        bind:value={kind}
      />

      <div class="grid grid-cols-2 gap-3">
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Tanggal mulai</span>
          <input type="date" bind:value={startDate} required class={field} />
        </label>
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-semibold">Sampai <span class="font-normal text-ink-3">(opsional)</span></span>
          <input type="date" bind:value={endDate} min={startDate} class={field} />
        </label>
        <span class="col-span-2 -mt-1 text-[13px] text-ink-3">Berlaku untuk semua pelajaranmu di tanggal ini</span>
      </div>

      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Alasan</span>
        <textarea
          bind:value={reason}
          required
          maxlength="500"
          rows="3"
          placeholder={kind === "sick" ? "Contoh: demam sejak semalam" : "Contoh: acara keluarga di luar kota"}
          class="{field} h-auto py-3"
        ></textarea>
      </label>

      <div class="flex flex-col gap-1.5">
        <span id="bukti-label" class="text-sm font-semibold">Surat atau bukti <span class="font-normal text-ink-3">(opsional)</span></span>
        <label
          class="flex min-h-14 items-center gap-3 rounded-[var(--radius-control)] border border-dashed border-ink-3 bg-raised px-3 py-3 transition-colors focus-within:outline-2 focus-within:outline-action hover:bg-sunken"
        >
          <input type="file" accept="application/pdf,image/jpeg,image/png" onchange={pickFile} class="sr-only" aria-labelledby="bukti-label" aria-describedby="bukti-hint" />
          <Icon name="plus" size={20} class="shrink-0 text-action" />
          <span class="min-w-0 truncate text-[15px] font-semibold text-action">{file ? file.name : "Pilih file"}</span>
        </label>
        <span id="bukti-hint" class="text-[13px] text-ink-3">PDF, JPG atau PNG, paling besar 5 MB</span>
      </div>

      {#if error}
        <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
      {/if}

      <button type="submit" disabled={submitting} class="h-12 rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover disabled:opacity-60">
        {submitting ? "Mengirim…" : kind === "sick" ? "Kirim laporan sakit" : "Kirim pengajuan izin"}
      </button>
    </form>
  {/if}
</main>
