<script lang="ts">
  import { admin, type AcademicYear } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, empty, field, primary, secondary } from "$lib/ui/form";

  let years = $state<AcademicYear[] | null>(null);
  let error = $state("");
  let modalOpen = $state(false);
  let year = $state("");
  let formError = $state("");
  let saving = $state(false);
  let busyId = $state<number | null>(null);
  let pendingActivate = $state<AcademicYear | null>(null);

  const load = () =>
    admin
      .get<AcademicYear[]>("/academic-years")
      .then((y) => (years = y))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  function openCreate() {
    year = "";
    formError = "";
    modalOpen = true;
  }

  async function add(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      await admin.post("/academic-years", { year: year.trim() });
      year = "";
      modalOpen = false;
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function confirmActivate() {
    if (!pendingActivate) return;
    const y = pendingActivate;
    busyId = y.id;
    error = "";
    try {
      await admin.post(`/academic-years/${y.id}/activate`);
      await load();
    } catch (err) {
      handleError(err, (m) => (error = m));
    } finally {
      busyId = null;
      pendingActivate = null;
    }
  }
</script>

<Section title="Tahun ajaran" hint="Kelas, pendaftaran siswa dan rekap memakai tahun ajaran yang aktif">
  {#snippet tools()}
    <button type="button" onclick={openCreate} class="{primary} h-11 gap-2 px-4 text-sm">
      <Icon name="plus" size={16} />
      <span>Tambah tahun ajaran</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}

    {#if years === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="space-y-2">
                <div class="h-4 w-28 rounded bg-sunken"></div>
                <div class="h-3 w-16 rounded bg-sunken"></div>
              </div>
              <div class="h-9 w-24 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if years.length === 0}
      <p class={empty}>Belum ada tahun ajaran. Tambahkan yang pertama</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each years as y (y.id)}
          <li class="flex items-center justify-between gap-3 rounded-[var(--radius-card)] border border-rule bg-raised p-4 shadow-[var(--shadow-card)]">
            <div class="min-w-0">
              <p class="font-bold text-ink">{y.year}</p>
              <p class="text-[13px] text-ink-3">{y.study_groups} kelas</p>
            </div>
            {#if y.is_active}
              <span class="rounded-[var(--radius-chip)] bg-present-soft px-2.5 py-1 text-[13px] font-semibold text-present-ink">Aktif</span>
            {:else}
              <button
                type="button"
                disabled={busyId !== null}
                onclick={() => (pendingActivate = y)}
                class="{secondary} h-11 shrink-0 px-3.5 text-sm"
              >
                {busyId === y.id ? "Mengaktifkan…" : "Jadikan aktif"}
              </button>
            {/if}
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar tahun ajaran" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Tahun Ajaran</th>
                <th scope="col" class="px-5 py-3.5">Jumlah Kelas</th>
                <th scope="col" class="px-5 py-3.5">Status</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each years as y (y.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5 font-bold text-ink">{y.year}</td>
                  <td class="px-5 py-3.5 text-ink-2">{y.study_groups} kelas</td>
                  <td class="px-5 py-3.5">
                    {#if y.is_active}
                      <span class="inline-flex items-center gap-1.5 rounded-[var(--radius-chip)] bg-present-soft px-2.5 py-0.5 text-xs font-semibold text-present-ink">
                        <span class="size-1.5 rounded-full bg-present"></span>
                        Aktif
                      </span>
                    {:else}
                      <span class="inline-flex rounded-[var(--radius-chip)] bg-sunken px-2.5 py-0.5 text-xs font-semibold text-ink-3">
                        Tidak aktif
                      </span>
                    {/if}
                  </td>
                  <td class="px-5 py-3.5 text-right">
                    {#if !y.is_active}
                      <button
                        type="button"
                        disabled={busyId !== null}
                        onclick={() => (pendingActivate = y)}
                        class="{secondary} h-10 px-3.5 text-sm"
                      >
                        {busyId === y.id ? "Mengaktifkan…" : "Jadikan aktif"}
                      </button>
                    {:else}
                      <span class="text-xs text-ink-3">Periode berjalan</span>
                    {/if}
                  </td>
                </tr>
              {/each}
            </tbody>
          </table>
        </div>
      </div>
    {/if}
  {/snippet}
</Section>

<FormModal bind:open={modalOpen} title="Tambah tahun ajaran">
  <form class="flex flex-col gap-4" onsubmit={add}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Tahun ajaran</span>
      <input bind:value={year} required placeholder="2027/2028" inputmode="numeric" pattern={"\\d{4}/\\d{4}"} class={field} />
      <span class="text-[13px] text-ink-3">Tahun ajaran baru belum aktif sampai kamu mengaktifkannya</span>
    </label>
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-end">
      <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Batal</button>
      <button type="submit" disabled={saving} class="{primary} h-11 sm:w-auto">{saving ? "Menyimpan…" : "Tambah"}</button>
    </div>
  </form>
</FormModal>

<ConfirmDialog
  open={pendingActivate !== null}
  title="Aktifkan tahun ajaran?"
  message={pendingActivate
    ? `Jadikan tahun ajaran ${pendingActivate.year} aktif? Semua guru dan siswa langsung melihat jadwal tahun ajaran ini.`
    : ""}
  confirmLabel="Jadikan aktif"
  busy={busyId !== null}
  onconfirm={confirmActivate}
/>
