<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { WEEKDAYS, admin, type AdminSchedule, type AdminTeacher, type Room, type StudyGroup, type Subject } from "$lib/admin";
  import ConfirmDialog from "$lib/admin/ConfirmDialog.svelte";
  import FormModal from "$lib/admin/FormModal.svelte";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { hhmm, subjectTone } from "$lib/time";
  import Icon from "$lib/ui/Icon.svelte";
  import Segmented from "$lib/ui/Segmented.svelte";
  import { alert, destructive, empty, field, primary, secondary } from "$lib/ui/form";

  // A kelas' week: day columns on desktop, a day picker on phones
  const wide = new MediaQuery("min-width: 1024px");

  let groups = $state<StudyGroup[]>([]);
  let subjects = $state<Subject[]>([]);
  let teachers = $state<AdminTeacher[]>([]);
  let rooms = $state<Room[]>([]);
  let groupId = $state("");
  let lessons = $state<AdminSchedule[] | null>(null);
  let error = $state("");
  const todayDow = new Date().getDay() || 7;
  let day = $state(String(todayDow > 6 ? 1 : todayDow));

  let modalOpen = $state(false);
  let editing = $state<AdminSchedule | null>(null);
  const blank = () => ({ day_of_week: day, start_time: "", end_time: "", subject_id: "", teacher_id: "", room_id: "" });
  let f = $state(blank());
  let formError = $state("");
  let saving = $state(false);
  let confirmDelete = $state(false);

  const days = $derived(WEEKDAYS.filter((d) => d.value <= 6 || lessons?.some((l) => l.day_of_week === 7)));
  const byDay = (d: number) => (lessons ?? []).filter((l) => l.day_of_week === d).sort((a, b) => a.start_time.localeCompare(b.start_time));

  $effect(() => {
    Promise.all([
      admin.get<StudyGroup[]>("/study-groups"),
      admin.get<Subject[]>("/subjects"),
      admin.get<AdminTeacher[]>("/teachers"),
      admin.get<Room[]>("/rooms"),
    ])
      .then(([g, s, t, r]) => {
        groups = g;
        subjects = s;
        teachers = t;
        rooms = r;
        groupId = String(g[0]?.id ?? "");
      })
      .catch((e) => handleError(e, (m) => (error = m)));
  });

  const load = () =>
    admin
      .get<AdminSchedule[]>(`/schedules?study_group_id=${groupId}`)
      .then((l) => (lessons = l))
      .catch((e) => handleError(e, (m) => (error = m)));

  $effect(() => {
    if (!groupId) return;
    lessons = null;
    editing = null;
    load();
  });

  function edit(l: AdminSchedule | null) {
    editing = l;
    formError = "";
    f = l
      ? { day_of_week: String(l.day_of_week), start_time: hhmm(l.start_time), end_time: hhmm(l.end_time), subject_id: String(l.subject_id), teacher_id: String(l.teacher_id), room_id: String(l.room_id) }
      : blank();
    modalOpen = true;
  }

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    try {
      const body = { ...f, study_group_id: groupId };
      if (editing) await admin.put(`/schedules/${editing.id}`, body);
      else await admin.post("/schedules", body);
      day = f.day_of_week;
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
      await admin.del(`/schedules/${editing.id}`);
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

{#snippet lessonButton(l: AdminSchedule)}
  <button
    type="button"
    onclick={() => edit(l)}
    class="block w-full border-b border-rule text-left transition-colors last:border-b-0 hover:bg-sunken/50 lg:p-3"
  >
    <span class="grid grid-cols-[68px_1fr] lg:block">
      <span class="py-3.5 pl-4 text-sm font-bold text-ink lg:p-0 lg:text-[12px]">
        {hhmm(l.start_time)}<span class="block font-normal text-ink-3 lg:inline"><span class="hidden lg:inline">–</span>{hhmm(l.end_time)}</span>
      </span>
      <span class="min-w-0 border-l border-rule py-3.5 pr-4 pl-3 lg:mt-1.5 lg:block lg:border-0 lg:p-0">
        <span class="flex items-start gap-1.5 text-sm font-bold text-ink">
          <span class="mt-1.5 size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(l.subject)}"></span>
          <span class="min-w-0 break-words">{l.subject}</span>
        </span>
        <span class="mt-0.5 block truncate text-[13px] text-ink-2" title={l.teacher}>{l.teacher}</span>
        <span class="block truncate text-[12px] text-ink-3">{l.room}</span>
      </span>
    </span>
  </button>
{/snippet}

<Section title="Jadwal pelajaran" hint="Pilih pelajaran untuk mengubah. Server menolak jadwal yang bentrok">
  {#snippet tools()}
    {#if groups.length}
      <label class="flex w-full flex-col gap-1.5 text-sm font-semibold sm:w-auto sm:flex-row sm:items-center sm:gap-2.5">
        <span>Kelas</span>
        <select bind:value={groupId} class="{field} h-11 w-full sm:w-auto">
          {#each groups as g (g.id)}<option value={String(g.id)}>{g.name}</option>{/each}
        </select>
      </label>
    {/if}
    <button type="button" disabled={!groupId} onclick={() => edit(null)} class="{primary} h-11 w-full gap-2 px-4 text-sm sm:w-auto">
      <Icon name="plus" size={16} />
      <span>Tambah pelajaran</span>
    </button>
  {/snippet}

  {#snippet list()}
    {#if error}<p role="alert" class="mb-4 {alert}">{error}</p>{/if}
    {#if !groups.length && !error}
      <p class={empty}>Buat kelas dulu di bagian Kelas</p>
    {:else if lessons === null}
      <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
        <div class="grid grid-cols-1 gap-4 sm:grid-cols-3 lg:grid-cols-6 animate-pulse">
          {#each [1, 2, 3, 4, 5, 6] as n (n)}
            <div class="space-y-3">
              <div class="h-5 w-16 rounded bg-sunken"></div>
              <div class="h-16 rounded bg-sunken"></div>
              <div class="h-16 rounded bg-sunken"></div>
            </div>
          {/each}
        </div>
      </div>
    {:else if wide.current}
      <div
        class="grid overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]"
        style="grid-template-columns: repeat({days.length}, minmax(0, 1fr))"
      >
        {#each days as d (d.value)}
          <div class="min-w-0 border-r border-rule last:border-r-0">
            <h3 class="border-b border-rule bg-sunken/70 px-3 py-2.5 text-xs font-semibold tracking-wide text-ink-2 uppercase">{d.label}</h3>
            {#each byDay(d.value) as l (l.id)}
              {@render lessonButton(l)}
            {:else}
              <p class="p-3 text-[13px] text-ink-3">Kosong</p>
            {/each}
          </div>
        {/each}
      </div>
    {:else}
      <div class="space-y-3">
        <Segmented label="Pilih hari" options={days.map((d) => ({ value: String(d.value), label: d.label.slice(0, 3) }))} bind:value={day} />
        <div class="overflow-hidden rounded-[var(--radius-card)] border border-rule bg-raised shadow-[var(--shadow-card)]">
          {#each byDay(Number(day)) as l (l.id)}
            {@render lessonButton(l)}
          {:else}
            <p class="m-4 {empty}">Belum ada pelajaran di hari ini</p>
          {/each}
        </div>
      </div>
    {/if}
  {/snippet}
</Section>

<FormModal bind:open={modalOpen} title={editing ? `Ubah ${editing.subject}` : "Tambah pelajaran"}>
  <form class="flex flex-col gap-4" onsubmit={save}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Hari</span>
      <select bind:value={f.day_of_week} required class={field}>
        {#each WEEKDAYS as d (d.value)}<option value={String(d.value)}>{d.label}</option>{/each}
      </select>
    </label>
    <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Mulai</span>
        <input bind:value={f.start_time} required placeholder="07.00" inputmode="numeric" pattern={"\\d{2}[.:]\\d{2}"} class={field} />
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Selesai</span>
        <input bind:value={f.end_time} required placeholder="08.20" inputmode="numeric" pattern={"\\d{2}[.:]\\d{2}"} class={field} />
      </label>
    </div>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Mata pelajaran</span>
      <select bind:value={f.subject_id} required class={field}>
        <option value="" disabled>Pilih mapel</option>
        {#each subjects as s (s.id)}<option value={String(s.id)}>{s.name} (kelas {s.grade_level})</option>{/each}
      </select>
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Guru</span>
      <select bind:value={f.teacher_id} required class={field}>
        <option value="" disabled>Pilih guru</option>
        {#each teachers as t (t.id)}<option value={String(t.id)}>{t.name}</option>{/each}
      </select>
    </label>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Ruang</span>
      <select bind:value={f.room_id} required class={field}>
        <option value="" disabled>Pilih ruang</option>
        {#each rooms as r (r.id)}<option value={String(r.id)}>{r.name}</option>{/each}
      </select>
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
        <button type="submit" disabled={saving || !groupId} class="{primary} h-11 sm:w-auto">
          {saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah pelajaran"}
        </button>
      </div>
    </div>
  </form>
</FormModal>

<ConfirmDialog
  bind:open={confirmDelete}
  title="Hapus jadwal pelajaran?"
  message={editing ? `Hapus ${editing.subject} hari ${WEEKDAYS[editing.day_of_week - 1].label}? Riwayat presensinya tetap tersimpan.` : ""}
  confirmLabel="Hapus"
  variant="destructive"
  busy={saving}
  onconfirm={remove}
/>
