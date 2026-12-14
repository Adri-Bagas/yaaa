<script lang="ts">
  import { ROLE_LABEL, type Account } from "$lib/admin";

  // Login data attached to a student, teacher or staff profile. Profiles can
  // exist without an account, so this must render a clear empty state.
  let { account }: { account: Account | null } = $props();

  const lastLogin = (iso: string | null) =>
    iso ? new Date(iso).toLocaleString("id-ID", { dateStyle: "medium", timeStyle: "short" }) : null;
</script>

<section class="rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
  <h3 class="text-base font-bold text-ink">Akun login</h3>
  {#if account}
    <dl class="mt-3 space-y-2.5 text-sm">
      <div class="flex items-start justify-between gap-4">
        <dt class="text-ink-3">Nama akun</dt>
        <dd class="text-right font-semibold text-ink">{account.name}</dd>
      </div>
      <div class="flex items-start justify-between gap-4">
        <dt class="text-ink-3">Email</dt>
        <dd class="break-all text-right font-semibold text-ink">{account.email}</dd>
      </div>
      <div class="flex items-start justify-between gap-4">
        <dt class="text-ink-3">Peran</dt>
        <dd class="flex flex-wrap justify-end gap-1.5">
          {#each account.roles as role (role)}
            <span class="rounded-[var(--radius-chip)] bg-action-soft px-2.5 py-0.5 text-xs font-semibold text-action">
              {ROLE_LABEL[role] ?? role}
            </span>
          {:else}
            <span class="text-ink-3">Tanpa peran</span>
          {/each}
        </dd>
      </div>
      <div class="flex items-start justify-between gap-4">
        <dt class="text-ink-3">Status</dt>
        <dd>
          <span
            class="rounded-[var(--radius-chip)] px-2.5 py-0.5 text-xs font-semibold {account.is_active
              ? 'bg-present-soft text-present-ink'
              : 'bg-absent-soft text-absent-ink'}"
          >
            {account.is_active ? "Aktif" : "Nonaktif"}
          </span>
        </dd>
      </div>
      <div class="flex items-start justify-between gap-4">
        <dt class="text-ink-3">Terakhir masuk</dt>
        <dd class="text-right text-ink-2">{lastLogin(account.last_login_at) ?? "Belum pernah"}</dd>
      </div>
    </dl>
  {:else}
    <p class="mt-1 text-sm text-ink-2">Profil ini belum terhubung ke akun login.</p>
  {/if}
</section>
