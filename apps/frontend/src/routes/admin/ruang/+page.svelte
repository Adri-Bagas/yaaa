<script lang="ts">
  import { admin, type Room } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
    import { alert, destructive, empty, field, primary, secondary } from "$lib/ui/form";

  let items = $state<Room[] | null>(null);
  let error = $state("");
  let editing = $state<Room | null>(null);
  let name = $state("");
  let venue = $state("");
  let formError = $state("");
  let saving = $state(false);

  const load = () =>
    admin
      .get<Room[]>("/rooms")
      .then((l) => (items = l))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  function edit(s: Room | null) {
    editing = s;
    name = s?.name ?? "";
    venue = s?.venue ?? (items?.[0]?.venue ?? "");
    formError = "";
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), venue: venue.trim() };
      if (editing) await admin.put(`/rooms/${editing.id}`, body);
      else await admin.post("/rooms", body);
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function remove() {
    if (!editing || !confirm(`Hapus ruang ${editing.name}?`)) return;
    saving = true;
    try {
      await admin.del(`/rooms/${editing.id}`);
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

<Section title="Ruang" hint="Pilih baris untuk mengubah">
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if items === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if items.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Belum ada ruang</p>
    {:else}
      <ul class="border-t border-rule">
        {#each items as s (s.id)}
          <li class="border-b border-rule">
            <button type="button" aria-pressed={editing?.id === s.id} onclick={() => edit(s)} class="flex h-14 w-full items-center justify-between gap-3 px-5 text-left transition-colors hover:bg-raised lg:px-3 {editing?.id === s.id ? 'bg-raised' : ''}">
              <span class="truncate font-semibold">{s.name}</span>
              <span class="truncate text-sm text-ink-2">{s.venue ?? ""}</span>
            </button>
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">{editing ? `Ubah ${editing.name}` : "Tambah ruang"}</h3>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama</span><input bind:value={name} required maxlength="80" placeholder="R. 7A" class={field} /></label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Gedung</span>
        <input bind:value={venue} required maxlength="80" list="gedung" placeholder="Gedung A" class={field} />
        <datalist id="gedung">{#each [...new Set((items ?? []).map((r) => r.venue).filter(Boolean))] as v (v)}<option value={v}></option>{/each}</datalist>
        <span class="text-[13px] text-ink-3">Gedung baru dibuat otomatis kalau namanya belum ada</span>
      </label>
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
