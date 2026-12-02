<script lang="ts">
  import { admin, type AdminTeacher } from "$lib/admin";
  import Section from "$lib/admin/Section.svelte";
  import { handleError } from "$lib/auth";
  import { alert, empty, field, primary } from "$lib/ui/form";

  let teachers = $state<AdminTeacher[] | null>(null);
  let error = $state("");
  const blank = { name: "", employee_number: "", email: "", password: "" };
  let f = $state({ ...blank });
  let formError = $state("");
  let saving = $state(false);
  let created = $state("");

  const load = () =>
    admin
      .get<AdminTeacher[]>("/teachers")
      .then((t) => (teachers = t))
      .catch((e) => handleError(e, (m) => (error = m)));
  $effect(() => {
    load();
  });

  async function save(e: SubmitEvent) {
    e.preventDefault();
    saving = true;
    formError = "";
    created = "";
    try {
      await admin.post("/accounts", { kind: "teacher", ...f });
      created = `Akun ${f.name} dibuat`;
      f = { ...blank };
      await load();
    } catch (err) {
      handleError(err, (m) => (formError = m));
    } finally {
      saving = false;
    }
  }
</script>

<Section title="Guru" hint="Wali kelas diatur di bagian Kelas, jadwal mengajar di bagian Jadwal">
  {#snippet list()}
    {#if error}<p role="alert" class="mx-5 mb-3 {alert} lg:mx-0">{error}</p>{/if}
    {#if teachers === null}
      <p class="px-5 text-sm text-ink-2 lg:px-0">Memuat…</p>
    {:else if teachers.length === 0}
      <p class="mx-5 {empty} lg:mx-0">Belum ada guru</p>
    {:else}
      <ul class="border-t border-rule">
        {#each teachers as t (t.id)}
          <li class="flex min-h-16 items-center justify-between gap-3 border-b border-rule px-5 py-2 lg:px-3">
            <span class="min-w-0">
              <span class="block truncate font-semibold">{t.name}</span>
              <span class="block truncate text-[13px] text-ink-3">NIP {t.employee_number}{t.email ? ` · ${t.email}` : ""}</span>
            </span>
            <span class="shrink-0 text-right text-sm text-ink-2">
              <span class="block"><b class="font-bold text-ink">{t.lessons}</b> jam/minggu</span>
              {#if t.homeroom_of.length}<span class="block text-[13px]">Wali {t.homeroom_of.join(", ")}</span>{/if}
            </span>
          </li>
        {/each}
      </ul>
    {/if}
  {/snippet}
  {#snippet form()}
    <form class="flex flex-col gap-4" onsubmit={save}>
      <h3 class="font-bold">Tambah guru</h3>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Nama lengkap</span><input bind:value={f.name} required maxlength="120" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">NIP atau nomor pegawai</span><input bind:value={f.employee_number} required maxlength="30" inputmode="numeric" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Email untuk masuk</span><input type="email" bind:value={f.email} required autocomplete="off" class={field} /></label>
      <label class="flex flex-col gap-1.5"><span class="text-sm font-semibold">Kata sandi awal</span><input type="text" bind:value={f.password} required minlength="8" autocomplete="new-password" class={field} /><span class="text-[13px] text-ink-3">Minimal 8 karakter</span></label>
      {#if formError}<p role="alert" class={alert}>{formError}</p>{/if}
      {#if created}<p role="status" class="rounded-[var(--radius-control)] bg-present-soft p-3 text-sm font-semibold text-present-ink">{created}</p>{/if}
      <button type="submit" disabled={saving} class={primary}>{saving ? "Menyimpan…" : "Tambah guru"}</button>
    </form>
  {/snippet}
</Section>
