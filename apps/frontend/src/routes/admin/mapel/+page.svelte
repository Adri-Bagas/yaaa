<script lang="ts">
  import { admin, type Subject } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, destructive, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let items = $state<Subject[] | null>(null);
  let error = $state("");
  let modalOpen = $state(false);
  let editing = $state<Subject | null>(null);
  let name = $state("");
  let grade = $state("7");
  let formError = $state("");
  let saving = $state(false);
  let confirmDelete = $state(false);

  const load = () =>
    admin
      .get<Subject[]>("/subjects")
      .then((l) => (items = l))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  function edit(s: Subject | null) {
    editing = s;
    name = s?.name ?? "";
    grade = String(s?.grade_level ?? 7);
    formError = "";
    modalOpen = true;
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), grade_level: Number(grade) };
      if (editing) await admin.put(`/subjects/${editing.id}`, body);
      else await admin.post("/subjects", body);
      modalOpen = false;
      editing = null;
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function remove() {
    if (!editing) return;
    saving = true;
    try {
      await admin.del(`/subjects/${editing.id}`);
      modalOpen = false;
      editing = null;
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

<Section title="Mata pelajaran" hint="Pilih baris untuk mengubah">
  {#snippet tools()}
    <button type="button" onclick={() => edit(null)} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
      <Icon name="plus" size={16} />
      <span>Tambah mapel</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}

    {#if items === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="h-4 w-40 rounded bg-sunken"></div>
              <div class="h-4 w-16 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if items.length === 0}
      <p class={empty}>Belum ada mata pelajaran</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each items as s (s.id)}
          <li class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
            <a
              href={`/admin/mapel/${s.id}`}
              class="flex min-h-14 w-full items-center justify-between gap-3 p-4 text-left transition-colors hover:bg-sunken/40"
            >
              <span class="flex min-w-0 items-center gap-2.5 font-semibold text-ink">
                <span class="size-3 shrink-0 rounded-[2px]" style="background: {subjectTone(s.name)}"></span>
                <span class="truncate">{s.name}</span>
              </span>
              <span class="shrink-0 rounded-[var(--radius-chip)] bg-sunken px-2.5 py-0.5 text-xs font-semibold text-ink-2">
                Kelas {s.grade_level}
              </span>
            </a>
            <div class="flex justify-end gap-1 border-t border-rule px-2 py-1">
              <a href={`/admin/mapel/${s.id}`} class={textButton}>Detail</a>
              <button type="button" onclick={() => edit(s)} class={textButton}>Ubah</button>
            </div>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar mata pelajaran" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Mata Pelajaran</th>
                <th scope="col" class="px-5 py-3.5">Tingkat</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each items as s (s.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5">
                    <span class="flex items-center gap-2.5 font-semibold text-ink">
                      <span class="size-3 shrink-0 rounded-[2px]" style="background: {subjectTone(s.name)}"></span>
                      <span>{s.name}</span>
                    </span>
                  </td>
                  <td class="px-5 py-3.5 text-ink-2">Kelas {s.grade_level}</td>
                  <td class="px-5 py-3.5 text-right">
                    <a href={`/admin/mapel/${s.id}`} class={textButton}>Detail</a>
                    <button
                      type="button"
                      onclick={() => edit(s)}
                      class="inline-flex min-h-10 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-action hover:bg-sunken"
                    >
                      Ubah
                    </button>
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

<FormModal bind:open={modalOpen} title={editing ? `Ubah ${editing.name}` : "Tambah mata pelajaran"}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama</span>
      <input bind:value={name} required maxlength="80" placeholder="Matematika" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Tingkat</span>
      <input type="number" bind:value={grade} required min="1" max="12" class={field} />
    </label>
    {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
    <div class="flex flex-col-reverse gap-2.5 pt-2 sm:flex-row sm:justify-between">
      <div>
        {#if editing}
          <button type="button" onclick={() => (confirmDelete = true)} disabled={saving} class="{destructive} h-11 w-full sm:w-auto">Hapus</button>
        {/if}
      </div>
      <div class="flex flex-col-reverse gap-2.5 sm:flex-row">
        <button type="button" onclick={() => (modalOpen = false)} class="{secondary} h-11 sm:w-auto">Batal</button>
        <button type="submit" disabled={saving} class="{primary} h-11 sm:w-auto">{saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah"}</button>
      </div>
    </div>
  </form>
</FormModal>

<ConfirmDialog
  bind:open={confirmDelete}
  title="Hapus mata pelajaran?"
  message={editing ? `Hapus mapel ${editing.name}?` : ""}
  confirmLabel="Hapus"
  variant="destructive"
  busy={saving}
  onconfirm={remove}
/>
