<script lang="ts">
  import { admin, type AcademicYear } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary, secondary } from "$lib/ui/form";

  let years = $state<AcademicYear[] | null>(null);
  let error = $state("");
  let year = $state("");
  let formError = $state("");
  let saving = $state(false);
  let busyId = $state<number | null>(null);

  const load = () =>
    admin
      .get<AcademicYear[]>("/academic-years")
      .then((y) => (years = y))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  async function add(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      await admin.post("/academic-years", { year: year.trim() });
      year = "";
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function activate(y: AcademicYear) {
    if (!confirm(`Jadikan tahun ajaran ${y.year} aktif? Semua guru dan siswa langsung melihat jadwal tahun ajaran ini.`)) return;
    busyId = y.id;
    error = "";
    try {
      await admin.post(`/academic-years/${y.id}/activate`);
      await load();
    } catch (err) {
      handleError(err, (m) => (error = m));
    } finally {
      busyId = null;
    }
  }
</script>

<Section title="Tahun ajaran" hint="Kelas, pendaftaran siswa dan rekap memakai tahun ajaran yang aktif">
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if years === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if years.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Belum ada tahun ajaran. Tambahkan yang pertama</p>
    {:else}
      <ul class="border-t border-rule">
        {#each years as y (y.id)}
          <li class="flex min-h-16 items-center justify-between gap-3 border-b border-rule px-5 py-2 lg:px-0">
            <span>
              <span class="block font-bold">{y.year}</span>
              <span class="block text-[13px] text-ink-3">{y.study_groups} kelas</span>
            </span>
            {#if y.is_active}
              <span class="rounded-[6px] bg-present-soft px-2 py-0.5 text-[13px] font-semibold text-present-ink">Aktif</span>
            {:else}
              <button type="button" disabled={busyId !== null} onclick={() => activate(y)} class="{secondary} h-11 text-sm">{busyId === y.id ? "Mengaktifkan…" : "Jadikan aktif"}</button>
            {/if}
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={add}>
      <h3 class="font-bold">Tambah tahun ajaran</h3>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Tahun ajaran</span>
        <input bind:value={year} required placeholder="2027/2028" inputmode="numeric" pattern={"\\d{4}/\\d{4}"} class={field} />
        <span class="text-[13px] text-ink-3">Tahun ajaran baru belum aktif sampai kamu mengaktifkannya</span>
      </label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      <button type="submit" disabled={saving} class={primary}>{saving ? "Menyimpan…" : "Tambah"}</button>
    </form>
  {/snippet}
</Section>
