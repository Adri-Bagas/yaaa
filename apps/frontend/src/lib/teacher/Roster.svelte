<script lang="ts">
  import { api } from "$lib/api";
  import { STATUS_LABEL, WINDOW_LABEL } from "$lib/attendance";
  import { handleError } from "$lib/auth";
  import { serverClock, isoClock } from "$lib/servertime";
  import type { Correction, Counts as CountsType, Roster, RosterStudent, Status } from "$lib/teacher";
  import { hhmm, subjectTone } from "$lib/time";
  import Segmented from "$lib/ui/Segmented.svelte";
  import StatusChip from "$lib/ui/StatusChip.svelte";
  import StatusMark from "$lib/ui/StatusMark.svelte";
  import WindowStrip from "$lib/ui/WindowStrip.svelte";
  import { alert, empty, field, primary, secondary } from "$lib/ui/form";
  import Counts from "./Counts.svelte";

  // A lesson's roster on one date: every enrolled student with today's status, a filter, and corrections
  // with a required reason. Polls while the check-in window is open.
  let {
    scheduleId,
    date,
    showHeading = false,
    onchange,
  }: { scheduleId: number; date: string; showHeading?: boolean; onchange?: (counts: CountsType) => void } = $props();

  type Filter = "all" | "none" | "present" | "late" | "leave" | "absent";
  const match: Record<Filter, (s: RosterStudent) => boolean> = {
    all: () => true,
    none: (s) => !s.attendance,
    present: (s) => s.attendance?.status === "present",
    late: (s) => s.attendance?.status === "late",
    leave: (s) => s.attendance?.status === "excused" || s.attendance?.status === "sick",
    absent: (s) => s.attendance?.status === "absent",
  };

  let roster = $state<Roster | null>(null);
  let error = $state("");
  let filter = $state<Filter>("all");
  let clock = $state<() => Date>(() => new Date());
  let now = $state(new Date());

  // Correction panel: one student at a time; poll refreshes never touch these fields
  let editing = $state<number | null>(null);
  let choice = $state<Status>("present");
  let reason = $state("");
  let saving = $state(false);
  let formError = $state("");

  const students = $derived((roster?.students ?? []).filter(match[filter]));
  const counts = $derived.by<CountsType | null>(() => {
    if (!roster) return null;
    const c: CountsType = { total: 0, present: 0, late: 0, excused: 0, sick: 0, absent: 0, none: 0 };
    for (const s of roster.students) {
      c.total++;
      c[s.attendance?.status ?? "none"]++;
    }
    return c;
  });

  async function load() {
    try {
      const next = await api<Roster>(`/teacher/schedules/${scheduleId}/roster?date=${date}`);
      roster = next;
      clock = serverClock(next.now);
      now = clock();
      error = "";
    } catch (e) {
      handleError(e, (m) => (error = m));
    }
  }

  $effect(() => {
    // Reload when the lesson or date changes
    void scheduleId;
    void date;
    roster = null;
    editing = null;
    load();
  });

  $effect(() => {
    const tick = setInterval(() => (now = clock()), 15_000);
    const poll = setInterval(() => {
      if (roster?.lesson.window === "open" && !saving) load();
    }, 20_000);
    return () => {
      clearInterval(tick);
      clearInterval(poll);
    };
  });

  $effect(() => {
    if (counts) onchange?.(counts);
  });

  function toggle(s: RosterStudent) {
    if (editing === s.id) {
      editing = null;
      return;
    }
    editing = s.id;
    choice = s.attendance?.status ?? "present";
    reason = "";
    formError = "";
  }

  async function save(event: SubmitEvent, s: RosterStudent) {
    event.preventDefault();
    formError = "";
    if (!reason.trim()) {
      formError = "Tulis alasan perubahan dulu";
      return;
    }
    saving = true;
    try {
      const res = await api<{ attendance: RosterStudent["attendance"]; correction: Correction }>("/teacher/attendances", {
        method: "PUT",
        body: JSON.stringify({ schedule_id: scheduleId, student_id: s.id, date, status: choice, reason: reason.trim() }),
      });
      if (roster) {
        roster.students = roster.students.map((x) =>
          x.id === s.id ? { ...x, attendance: res.attendance, corrections: [res.correction, ...x.corrections] } : x,
        );
      }
      editing = null;
    } catch (e) {
      handleError(e, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }

  const statusName = (s: Status | null) => (s ? STATUS_LABEL[s] : "Belum absen");
  const when = (iso: string) =>
    `${new Date(iso.slice(0, 10)).toLocaleDateString("id-ID", { day: "numeric", month: "short" })} ${isoClock(iso)}`;
  const OPTIONS: Status[] = ["present", "late", "excused", "sick", "absent"];
</script>

{#if error}
  <p role="alert" class="m-5 {alert}">{error}</p>
{:else if !roster}
  <p class="p-5 text-sm text-ink-2">Memuat daftar siswa…</p>
{:else}
  {@const lesson = roster.lesson}
  {#if showHeading}
    <div class="border-b border-rule px-5 pt-5 pb-4">
      <h2 class="flex items-center gap-2 text-lg font-bold">
        <span class="size-2.5 shrink-0 rounded-[2px]" style="background: {subjectTone(lesson.subject)}"></span>
        <span class="truncate">{lesson.subject} · {lesson.study_group}</span>
      </h2>
      <p class="mt-1 text-sm text-ink-2">
        {lesson.period ? `Jam ke-${lesson.period} · ` : ""}{hhmm(lesson.start_time)}–{hhmm(lesson.end_time)}{lesson.room ? ` · ${lesson.room}` : ""} · {WINDOW_LABEL[lesson.window]}
      </p>
      {#if lesson.window === "open"}
        <div class="mt-3 max-w-[420px]"><WindowStrip start={lesson.start_time} end={lesson.end_time} {now} /></div>
      {/if}
    </div>
  {/if}

  <div class="flex flex-col gap-3 px-5 pt-4 pb-3">
    {#if counts}<Counts {counts} over={lesson.window === "over"} />{/if}
    <Segmented
      label="Saring siswa menurut status"
      options={[
        { value: "all", label: "Semua" },
        { value: "none", label: "Belum" },
        { value: "present", label: "Hadir" },
        { value: "late", label: "Terlambat" },
        { value: "leave", label: "Izin/sakit" },
        { value: "absent", label: "Alpa" },
      ]}
      bind:value={filter}
    />
    {#if lesson.window === "open"}
      <p class="text-[13px] text-ink-3" aria-live="polite">Diperbarui otomatis selama absen dibuka · terakhir {isoClock(roster.now)}</p>
    {/if}
  </div>

  {#if roster.students.length === 0}
    <p class="mx-5 mb-5 {empty}">Belum ada siswa yang terdaftar di kelas ini</p>
  {:else if students.length === 0}
    <p class="mx-5 mb-5 {empty}">Tidak ada siswa dengan status ini</p>
  {:else}
    <ul class="border-t border-rule">
      {#each students as s (s.id)}
        {@const a = s.attendance}
        {@const open = editing === s.id}
        <li class="border-b border-rule {open ? 'bg-raised' : ''}">
          <button
            type="button"
            aria-expanded={open}
            aria-controls="koreksi-{s.id}"
            onclick={() => toggle(s)}
            class="grid min-h-16 w-full grid-cols-[68px_1fr_auto] items-center text-left transition-colors hover:bg-raised"
          >
            <span class="pl-5 text-[13px] text-ink-3">{s.nis}</span>
            <span class="min-w-0 border-l border-rule py-3 pl-3">
              <span class="line-clamp-2 font-semibold" title={s.name}>{s.name}</span>
              <span class="block truncate text-[13px] text-ink-3">
                {#if a?.check_in_time}Absen {isoClock(a.check_in_time)}{:else if a?.request_attendance_id}Dari pengajuan yang disetujui{:else if !a}Belum ada catatan{:else if s.corrections.length}Dicatat guru{:else}Dicatat sistem{/if}{s.corrections.length ? ` · diubah ${s.corrections.length}×` : ""}
              </span>
            </span>
            <span class="pr-5 pl-2"><StatusChip status={a?.status ?? null} /></span>
          </button>

          {#if open}
            <div id="koreksi-{s.id}" class="px-5 pt-1 pb-5">
              <form class="flex flex-col gap-4" onsubmit={(e) => save(e, s)}>
                <fieldset>
                  <legend class="mb-2 text-sm font-semibold">Ubah status {s.name}</legend>
                  <div class="flex flex-wrap gap-2">
                    {#each OPTIONS as option (option)}
                      <label class="flex h-11 items-center gap-2 rounded-[var(--radius-control)] border border-rule bg-ground px-3 text-sm font-semibold has-checked:border-action has-checked:bg-raised has-checked:outline-1 has-checked:outline-action has-focus-visible:outline-2 has-focus-visible:outline-action">
                        <input type="radio" class="sr-only" name="status-{s.id}" value={option} bind:group={choice} />
                        <StatusMark status={option} size={12} />{STATUS_LABEL[option]}
                      </label>
                    {/each}
                  </div>
                </fieldset>
                <label class="flex flex-col gap-1.5">
                  <span class="text-sm font-semibold">Alasan perubahan</span>
                  <textarea bind:value={reason} required maxlength="500" rows="2" placeholder="Contoh: orang tua mengabari lewat telepon" class="{field} h-auto py-3"></textarea>
                  <span class="text-[13px] text-ink-3">Tercatat bersama nama dan waktumu</span>
                </label>
                {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
                <div class="flex gap-3">
                  <button type="submit" disabled={saving || choice === a?.status} class="{primary} flex-1">{saving ? "Menyimpan…" : "Simpan perubahan"}</button>
                  <button type="button" onclick={() => (editing = null)} class={secondary}>Batal</button>
                </div>
              </form>

              {#if s.corrections.length}
                <h3 class="mt-5 text-sm font-semibold text-ink-2">Riwayat perubahan</h3>
                <ol class="mt-2 flex flex-col gap-3 border-l border-rule pl-3">
                  {#each s.corrections as c (c.id)}
                    <li class="text-sm">
                      <p><span class="font-semibold">{c.by ?? "Guru"}</span> mengubah {statusName(c.from_status)} menjadi <span class="font-semibold">{statusName(c.to_status)}</span></p>
                      <p class="text-ink-2">{c.reason}</p>
                      <p class="text-[13px] text-ink-3">{when(c.at)}</p>
                    </li>
                  {/each}
                </ol>
              {/if}
            </div>
          {/if}
        </li>
      {/each}
    </ul>
  {/if}
{/if}
