<script lang="ts">
  import { page } from "$app/state";
  import { admin, type StaffProfile } from "$lib/admin";
  import AccountCard from "$lib/admin/AccountCard.svelte";
  import ProfileFields from "$lib/admin/ProfileFields.svelte";
  import { handleError } from "$lib/auth";
  import Icon from "$lib/ui/Icon.svelte";
  import { alert } from "$lib/ui/form";

  let profile = $state<StaffProfile | null>(null);
  let error = $state("");

  $effect(() => {
    admin
      .get<StaffProfile>(`/staffs/${page.params.id}`)
      .then((p) => (profile = p))
      .catch((e) => handleError(e, (m) => (error = m)));
  });
</script>

<svelte:head>
  <title>{profile?.staff.name ?? "Profil staff"} · HadirKu TU</title>
</svelte:head>

<div class="space-y-5">
  <a href="/admin/staff" class="inline-flex items-center gap-1.5 text-sm font-semibold text-action">
    <Icon name="back" size={16} />
    <span>Kembali ke daftar staff</span>
  </a>

  {#if error}
    <p role="alert" class={alert}>{error}</p>
  {:else if profile === null}
    <div class="h-28 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
    <div class="grid gap-4 lg:grid-cols-2">
      <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
      <div class="h-64 animate-pulse rounded-[var(--radius-card)] bg-sunken"></div>
    </div>
  {:else}
    <header>
      <h2 class="text-2xl font-bold tracking-tight text-ink">{profile.staff.name}</h2>
      <p class="mt-1 text-sm text-ink-2">NIP {profile.staff.employee_number}</p>
    </header>

    <div class="grid gap-4 lg:grid-cols-2">
      <AccountCard account={profile.account} />
      <ProfileFields
        title="Data staff"
        rows={[
          { label: "Nama lengkap", value: profile.staff.name },
          { label: "Nomor pegawai", value: profile.staff.employee_number },
          { label: "Email", value: profile.staff.email },
        ]}
      />
    </div>
  {/if}
</div>
