<script lang="ts">
  import { admin, type Room } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { currentPosition } from "$lib/location";
  import { isDesktop, openExternal } from "$lib/runtime";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert, destructive, empty, field, primary, secondary, textButton } from "$lib/ui/form";

  let items = $state<Room[] | null>(null);
  let error = $state("");
  let modalOpen = $state(false);
  let editing = $state<Room | null>(null);
  let name = $state("");
  let venue = $state("");
  let latitude = $state("");
  let longitude = $state("");
  let radius = $state("");
  let locating = $state(false);
  let locationNote = $state<{ tone: "ok" | "warn"; text: string } | null>(null);
  let formError = $state("");
  let saving = $state(false);
  let confirmDelete = $state(false);

  const hasPoint = $derived(latitude.trim() !== "" && longitude.trim() !== "");
  const mapUrl = $derived(`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(`${latitude},${longitude}`)}`);

  function accuracyLabel(meters: number) {
    return meters >= 1000 ? `${Math.round(meters / 1000)} km` : `${Math.round(meters)} m`;
  }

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
    locationNote = null;
    modalOpen = true;
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { name: name.trim(), venue: venue.trim(), latitude: latitude.trim(), longitude: longitude.trim(), radius: radius.trim() };
      if (editing) await admin.put(`/rooms/${editing.id}`, body);
      else await admin.post("/rooms", body);
      modalOpen = false;
      editing = null;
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
    locationNote = null;
    try {
      const p = await currentPosition();
      latitude = p.latitude.toFixed(6);
      longitude = p.longitude.toFixed(6);
      const accuracy = accuracyLabel(p.accuracy);
      // The server only accepts a check-in within 100 m, so a looser fix cannot be trusted as the room point.
      locationNote =
        p.accuracy <= 100
          ? { tone: "ok", text: `Titik diambil dengan akurasi ±${accuracy}` }
          : {
              tone: "warn",
              text: `Akurasi hanya ±${accuracy}. Titik ini masih perkiraan — cocokkan lewat peta atau isi lintang dan bujur manual`,
            };
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      locating = false;
    }
  }

  async function openMap() {
    if (!hasPoint) return;
    try {
      await openExternal(mapUrl);
    } catch (err) {
      handleError(err, (m) => (formError = m));
    }
  }

  function clearPoint() {
    latitude = "";
    longitude = "";
    locationNote = null;
  }

  async function remove() {
    if (!editing) return;
    saving = true;
    try {
      await admin.del(`/rooms/${editing.id}`);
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

<Section title="Ruang" hint="Pilih baris untuk mengubah">
  {#snippet tools()}
    <button type="button" onclick={() => edit(null)} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
      <Icon name="plus" size={16} />
      <span>Tambah ruang</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}

    {#if items === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
        <div class="divide-y divide-rule">
          {#each [1, 2, 3, 4] as n (n)}
            <div class="flex items-center justify-between px-5 py-4 animate-pulse">
              <div class="h-4 w-32 rounded bg-sunken"></div>
              <div class="h-4 w-28 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if items.length === 0}
      <p class={empty}>Belum ada ruang</p>
    {:else}
      <!-- Mobile Cards -->
      <ul class="space-y-3 md:hidden">
        {#each items as s (s.id)}
          <li>
            <button
              type="button"
              onclick={() => edit(s)}
              class="flex min-h-14 w-full items-center justify-between gap-3 rounded-[var(--radius-card)] border border-rule bg-raised p-4 text-left shadow-[var(--shadow-card)] transition-colors hover:bg-sunken/40"
            >
              <div class="min-w-0">
                <p class="truncate font-semibold text-ink">{s.name}</p>
                {#if s.venue}<p class="truncate text-[13px] text-ink-3">{s.venue}</p>{/if}
              </div>
              {#if s.latitude !== null}
                <span class="inline-flex shrink-0 items-center gap-1 rounded-[var(--radius-chip)] bg-present-soft px-2.5 py-1 text-xs font-semibold text-present-ink">
                  <Icon name="map-pin" size={13} />
                  <span>Cek lokasi</span>
                </span>
              {/if}
            </button>
          </li>
        {/each}
      </ul>

      <!-- Desktop Table -->
      <div class="hidden overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)] md:block">
        <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
        <div tabindex="0" role="region" aria-label="Daftar ruang" class="overflow-x-auto">
          <table class="w-full border-collapse text-left text-sm">
            <thead>
              <tr class="border-b border-rule bg-sunken/70 text-xs font-semibold tracking-wide text-ink-2 uppercase">
                <th scope="col" class="px-5 py-3.5">Ruang</th>
                <th scope="col" class="px-5 py-3.5">Gedung</th>
                <th scope="col" class="px-5 py-3.5">Lokasi Absen</th>
                <th scope="col" class="px-5 py-3.5 text-right">Aksi</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-rule">
              {#each items as s (s.id)}
                <tr class="transition-colors hover:bg-sunken/40">
                  <td class="px-5 py-3.5 font-semibold text-ink">{s.name}</td>
                  <td class="px-5 py-3.5 text-ink-2">{s.venue ?? "—"}</td>
                  <td class="px-5 py-3.5">
                    {#if s.latitude !== null}
                      <span class="inline-flex items-center gap-1.5 rounded-[var(--radius-chip)] bg-present-soft px-2.5 py-0.5 text-xs font-semibold text-present-ink">
                        <Icon name="map-pin" size={13} />
                        <span>Cek lokasi ({s.radius ?? 50} m)</span>
                      </span>
                    {:else}
                      <span class="text-xs text-ink-3">Bebas lokasi</span>
                    {/if}
                  </td>
                  <td class="px-5 py-3.5 text-right">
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

<FormModal bind:open={modalOpen} title={editing ? `Ubah ${editing.name}` : "Tambah ruang"}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Nama</span>
      <input bind:value={name} required maxlength="80" placeholder="R. 7A" class={field} />
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Gedung</span>
      <input bind:value={venue} required maxlength="80" list="gedung" placeholder="Gedung A" class={field} />
      <datalist id="gedung">{#each [...new Set((items ?? []).map((r) => r.venue).filter(Boolean))] as v (v)}<option value={v}></option>{/each}</datalist>
      <span class="text-[13px] text-ink-3">Gedung baru dibuat otomatis kalau namanya belum ada</span>
    </label>
    <fieldset class="flex flex-col gap-3 rounded-[var(--radius-card)] border border-rule bg-ground p-4">
      <legend class="px-1 text-sm font-semibold text-ink">Cek lokasi saat absen (opsional)</legend>
      <p class="text-[13px] leading-relaxed text-ink-3">
        {#if isDesktop}
          Desktop memakai layanan lokasi sistem, jadi titiknya bisa hanya perkiraan. Setelah menekan tombol, cocokkan lewat peta atau isi koordinat manual.
        {:else}
          Berdiri di dalam ruang ini, lalu tekan tombol di bawah. Siswa hanya bisa absen dalam radius ini.
        {/if}
      </p>
      <div class="flex flex-wrap items-center gap-2">
        <button type="button" onclick={useHere} disabled={locating} class="{secondary} h-11 gap-2 px-3 text-sm">
          <Icon name="map-pin" size={16} />
          <span>{locating ? "Membaca lokasi…" : "Pakai lokasi saya"}</span>
        </button>
        {#if hasPoint}
          <button type="button" onclick={openMap} class="{textButton}">
            <span>Lihat di peta</span>
          </button>
          <button type="button" onclick={clearPoint} class="inline-flex h-11 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-ink-3 hover:bg-sunken">
            <span>Kosongkan</span>
          </button>
        {/if}
      </div>
      {#if locationNote}
        <p
          role="status"
          class="rounded-[var(--radius-control)] p-3 text-[13px] font-medium {locationNote.tone === 'ok' ? 'bg-present-soft text-present-ink' : 'bg-late-soft text-late-ink'}"
        >
          {locationNote.text}
        </p>
      {/if}
      <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
        <label class="flex flex-col gap-1.5"><span class="text-[13px] text-ink-2">Lintang</span><input bind:value={latitude} inputmode="decimal" placeholder="-6.315200" class={field} /></label>
        <label class="flex flex-col gap-1.5"><span class="text-[13px] text-ink-2">Bujur</span><input bind:value={longitude} inputmode="decimal" placeholder="106.794800" class={field} /></label>
      </div>
      <label class="flex flex-col gap-1.5"><span class="text-[13px] text-ink-2">Radius (meter)</span><input bind:value={radius} type="number" min="10" max="1000" placeholder="50" class={field} /></label>
      <span class="text-[13px] text-ink-3">Kosongkan lintang dan bujur kalau absen di ruang ini tidak perlu cek lokasi. Radius kosong = 50 m.</span>
    </fieldset>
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
  title="Hapus ruang?"
  message={editing ? `Hapus ruang ${editing.name}?` : ""}
  confirmLabel="Hapus"
  variant="destructive"
  busy={saving}
  onconfirm={remove}
/>
