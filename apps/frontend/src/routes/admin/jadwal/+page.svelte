<script lang="ts">
  import { MediaQuery } from "svelte/reactivity";
  import { WEEKDAYS, admin, type AdminSchedule, type AdminTeacher, type Room, type StudyGroup, type Subject } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { hhmm, subjectTone } from "$lib/time";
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

  let editing = $state<AdminSchedule | null>(null);
  const blank = () => ({ day_of_week: day, start_time: "", end_time: "", subject_id: "", teacher_id: "", room_id: "" });
  let f = $state(blank());
  let formError = $state("");
  let saving = $state(false);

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
    edit(null);
    load();
  });

  function edit(l: AdminSchedule | null) {
    editing = l;
    formError = "";
    f = l
      ? { day_of_week: String(l.day_of_week), start_time: hhmm(l.start_time), end_time: hhmm(l.end_time), subject_id: String(l.subject_id), teacher_id: String(l.teacher_id), room_id: String(l.room_id) }
      : blank();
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
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  async function remove() {
    if (!editing || !confirm(`Hapus ${editing.subject} hari ${WEEKDAYS[editing.day_of_week - 1].label}? Riwayat presensinya tetap tersimpan`)) return;
    saving = true;
    try {
      await admin.del(`/schedules/${editing.id}`);
      edit(null);
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

{#snippet lessonButton(l: AdminSchedule)}
  <!-- Desktop day columns are narrow, so the time sits above the subject there; phones keep the timetable column -->
  <button type="button" aria-pressed={editing?.id === l.id} onclick={() => edit(l)} class="block w-full border-b border-rule text-left transition-colors hover:bg-raised lg:px-3 lg:py-3 {editing?.id === l.id ? 'bg-raised' : ''}">
    <span class="grid grid-cols-[68px_1fr] lg:block">
      <span class="py-3 pl-5 text-sm font-bold lg:p-0 lg:text-[13px]">{hhmm(l.start_time)}<span class="block font-normal text-ink-3 lg:inline"><span class="hidden lg:inline">–</span>{hhmm(l.end_time)}</span></span>
      <span class="min-w-0 border-l border-rule py-3 pr-5 pl-3 lg:mt-1 lg:block lg:border-0 lg:p-0">
        <span class="flex items-start gap-1.5 text-sm font-bold"><span class="mt-1.5 size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(l.subject)}"></span><span class="min-w-0 break-words">{l.subject}</span></span>
        <span class="block truncate text-[13px] text-ink-2" title={l.teacher}>{l.teacher}</span>
        <span class="block truncate text-[13px] text-ink-3">{l.room}</span>
      </span>
    </span>
  </button>
{/snippet}

<Section title="Jadwal pelajaran" hint="Pilih pelajaran untuk mengubah. Server menolak jadwal yang bentrok">
  {#snippet tools()}
    {#if groups.length}
      <label class="flex items-center gap-2 text-sm font-semibold">
        Kelas
        <select bind:value={groupId} class="{field} h-11 w-auto">{#each groups as g (g.id)}<option value={String(g.id)}>{g.name}</option>{/each}</select>
      </label>
    {/if}
  {/snippet}
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if !groups.length && !error}
      <p class="mx-5 {empty} lg:mx-0">Buat kelas dulu di bagian Kelas</p>
    {:else if lessons === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if wide.current}
      <div class="grid border-t border-l border-rule" style="grid-template-columns: repeat({days.length}, minmax(0, 1fr))">
        {#each days as d (d.value)}
          <div class="min-w-0 border-r border-rule">
            <h3 class="border-b border-rule bg-sunken px-3 py-2 text-sm font-semibold text-ink-2">{d.label}</h3>
            {#each byDay(d.value) as l (l.id)}{@render lessonButton(l)}{:else}<p class="p-3 text-[13px] text-ink-3">Kosong</p>{/each}
          </div>
        {/each}
      </div>
    {:else}
      <div class="px-5 pb-3"><Segmented label="Pilih hari" options={days.map((d) => ({ value: String(d.value), label: d.label.slice(0, 3) }))} bind:value={day} /></div>
      <div class="border-t border-rule">
        {#each byDay(Number(day)) as l (l.id)}{@render lessonButton(l)}{:else}<p class="m-5 {empty}">Belum ada pelajaran di hari ini</p>{/each}
      </div>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">{editing ? `Ubah ${editing.subject}` : "Tambah pelajaran"}</h3>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Hari</span>
        <select bind:value={f.day_of_week} required class={field}>{#each WEEKDAYS as d (d.value)}<option value={String(d.value)}>{d.label}</option>{/each}</select>
      </label>
      <div class="grid grid-cols-2 gap-3">
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Mulai</span><input bind:value={f.start_time} required placeholder="07.00" inputmode="numeric" pattern={"\\d{2}[.:]\\d{2}"} class={field} /></label>
        <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Selesai</span><input bind:value={f.end_time} required placeholder="08.20" inputmode="numeric" pattern={"\\d{2}[.:]\\d{2}"} class={field} /></label>
      </div>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Mata pelajaran</span>
        <select bind:value={f.subject_id} required class={field}><option value="" disabled>Pilih mapel</option>{#each subjects as s (s.id)}<option value={String(s.id)}>{s.name} (kelas {s.grade_level})</option>{/each}</select>
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Guru</span>
        <select bind:value={f.teacher_id} required class={field}><option value="" disabled>Pilih guru</option>{#each teachers as t (t.id)}<option value={String(t.id)}>{t.name}</option>{/each}</select>
      </label>
      <label class="flex flex-col gap-1.5">
        <span class="text-sm font-semibold">Ruang</span>
        <select bind:value={f.room_id} required class={field}><option value="" disabled>Pilih ruang</option>{#each rooms as r (r.id)}<option value={String(r.id)}>{r.name}</option>{/each}</select>
      </label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      <button type="submit" disabled={saving || !groupId} class={primary}>{saving ? "Menyimpan…" : editing ? "Simpan perubahan" : "Tambah pelajaran"}</button>
      {#if editing}
        <div class="flex gap-3">
          <button type="button" onclick={() => edit(null)} class="{secondary} flex-1">Batal</button>
          <button type="button" onclick={remove} disabled={saving} class="{destructive} flex-1">Hapus</button>
        </div>
      {/if}
    </form>
  {/snippet}
</Section>
