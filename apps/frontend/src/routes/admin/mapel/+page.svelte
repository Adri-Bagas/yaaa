<script lang="ts">
  import { admin, type Subject } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { subjectTone } from "$lib/time";
  import { alert, destructive, empty, field, primary, secondary } from "$lib/ui/form";

  let items = $state<Subject[] | null>(null);
  let error = $state("");
  let editing = $state<Subject | null>(null);
  let name = $state("");
  let grade = $state("7");
  let formError = $state("");
  let saving = $state(false);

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
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), grade_level: Number(grade) };
      if (editing) await admin.put(`/subjects/${editing.id}`, body);
      else await admin.post("/subjects", body);
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function remove() {
    if (!editing || !confirm(`Hapus mapel ${editing.name}?`)) return;
    saving = true;
    try {
      await admin.del(`/subjects/${editing.id}`);
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

<Section title="Mata pelajaran" hint="Pilih baris untuk mengubah">
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if items === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if items.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Belum ada mata pelajaran</p>
    {:else}
      <ul class="border-t border-rule">
        {#each items as s (s.id)}
          <li class="border-b border-rule">
            <button type="button" aria-pressed={editing?.id === s.id} onclick={() => edit(s)} class="flex h-14 w-full items-center justify-between gap-3 px-5 text-left transition-colors hover:bg-raised lg:px-3 {editing?.id === s.id ? 'bg-raised' : ''}">
              <span class="flex min-w-0 items-center gap-2 font-semibold"><span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(s.name)}"></span><span class="truncate">{s.name}</span></span>
              <span class="text-sm text-ink-2">Kelas {s.grade_level}</span>
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">{editing ? `Ubah ${editing.name}` : "Tambah mata pelajaran"}</h3>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama</span><input bind:value={name} required maxlength="80" placeholder="Matematika" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Tingkat</span><input type="number" bind:value={grade} required min="1" max="12" class={field} /></label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      <button type="submit" disabled={saving} class={primary}>{saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah"}</button>
      {#if editing}
        <div class="flex gap-3">
          <button type="button" onclick={() => edit(null)} class="{secondary} flex-1">Batal</button>
          <button type="button" onclick={remove} disabled={saving} class="{destructive} flex-1">Hapus</button>
        </div>
      {/if}
    </form>
  {/snippet}
</Section>
