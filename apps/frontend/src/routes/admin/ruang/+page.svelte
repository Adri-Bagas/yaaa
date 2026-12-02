<script lang="ts">
  import { admin, type Room } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { currentPosition } from "$lib/location";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, destructive, empty, field, primary, secondary } from "$lib/ui/form";

  let items = $state<Room[] | null>(null);
  let error = $state("");
  let editing = $state<Room | null>(null);
  let name = $state("");
  let venue = $state("");
  let latitude = $state("");
  let longitude = $state("");
  let radius = $state("");
  let locating = $state(false);
  let accuracyNote = $state("");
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
    latitude = s?.latitude?.toString() ?? "";
    longitude = s?.longitude?.toString() ?? "";
    radius = s?.radius?.toString() ?? "";
    formError = "";
    accuracyNote = "";
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), venue: venue.trim(), latitude: latitude.trim(), longitude: longitude.trim(), radius: radius.trim() };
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

  async function useHere() {
    locating = true;
    formError = "";
    try {
      const p = await currentPosition();
      // Same 100 m cap the server uses for student check-ins; a laptop's IP-based fix is usually far worse
      if (p.accuracy > 100) {
        formError = `Lokasi kurang akurat (±${Math.round(p.accuracy)} m). Buka halaman ini di ponsel dari dalam ruang, lalu coba lagi`;
        return;
      }
      latitude = p.latitude.toFixed(6);
      longitude = p.longitude.toFixed(6);
      accuracyNote = `Titik diambil dengan akurasi ±${Math.round(p.accuracy)} m`;
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      locating = false;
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
              <span class="flex items-center gap-1.5 truncate text-sm text-ink-2">{s.venue ?? ""}{#if s.latitude !== null}<Icon name="map-pin" size={14} />cek lokasi{/if}</span>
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
      <fieldset class="flex flex-col gap-3">
        <legend class="text-sm font-semibold">Cek lokasi saat absen (opsional)</legend>
        <span class="text-[13px] text-ink-3">Berdiri di dalam ruang ini dengan ponsel, lalu tekan tombol di bawah. Siswa hanya bisa absen dalam radius ini</span>
        <div class="flex gap-3">
          <label class="flex flex-1 flex-col gap-1.5"><span class="text-[13px] text-ink-2">Lintang</span><input bind:value={latitude} inputmode="decimal" placeholder="-6.315200" class={field} /></label>
          <label class="flex flex-1 flex-col gap-1.5"><span class="text-[13px] text-ink-2">Bujur</span><input bind:value={longitude} inputmode="decimal" placeholder="106.794800" class={field} /></label>
        </div>
        <label class="flex flex-col gap-1.5"><span class="text-[13px] text-ink-2">Radius (meter)</span><input bind:value={radius} type="number" min="10" max="1000" placeholder="50" class={field} /></label>
        <button type="button" onclick={useHere} disabled={locating} class={secondary}>{locating ? "Membaca lokasi…" : "Pakai lokasi saya sekarang"}</button>
        {#if accuracyNote}<span role="status" class="text-[13px] text-ink-2">{accuracyNote}</span>{/if}
        <span class="text-[13px] text-ink-3">Kosongkan lintang dan bujur kalau absen di ruang ini tidak perlu cek lokasi. Radius kosong = 50 m</span>
      </fieldset>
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
