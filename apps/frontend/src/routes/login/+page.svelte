<script lang="ts">
  import { goto } from "$app/navigation";
  import { api, session, type User } from "$lib/api";
  import { finishOnboarding } from "$lib/onboarding";

  let email = $state("");
  let password = $state("");
  let showPassword = $state(false);
  let error = $state("");
  let loading = $state(false);

  async function login(event: SubmitEvent) {
    event.preventDefault();
    error = "";
    loading = true;
    try {
      const res = await api<{ token: string; user: User }>("/auth/login", {
        method: "POST",
        body: JSON.stringify({ email, password }),
      });
      session.save(res.token, res.user);
      finishOnboarding();
      goto("/beranda", { replaceState: true });
    } catch (e) {
      error = e instanceof Error ? e.message : "Gagal masuk";
    } finally {
      loading = false;
    }
  }
</script>

<main class="mx-auto flex min-h-dvh max-w-[430px] flex-col gap-5 px-6 pt-16">
  <a href="/mulai" aria-label="Kembali" class="flex size-10 items-center justify-center rounded-full border border-border bg-surface">
    <img src="/icons/chevron-left.svg" alt="" width="22" height="22" class="icon-ink" />
  </a>
  <div class="flex flex-col gap-1.5">
    <h1 class="text-[28px] leading-normal font-bold tracking-tight">Selamat datang kembali</h1>
    <p class="text-sm text-text-secondary">Masuk untuk melihat jadwal dan presensimu.</p>
  </div>

  <form class="flex flex-col gap-5" onsubmit={login}>
    <div class="flex flex-col gap-4">
      <label class="flex flex-col gap-1.5">
        <span class="text-[13px] font-medium">Email</span>
        <input
          type="email"
          bind:value={email}
          required
          autocomplete="username"
          placeholder="contoh: siswa@sekolah.sch.id"
          class="h-[52px] rounded-[14px] border border-border bg-surface px-4 text-[15px] placeholder:text-text-secondary focus:outline-2 focus:outline-primary"
        />
      </label>

      <label class="flex flex-col gap-1.5">
        <span class="text-[13px] font-medium">Kata sandi</span>
        <span class="flex h-[52px] items-center gap-2.5 rounded-[14px] border border-border bg-surface px-4 focus-within:outline-2 focus-within:outline-primary">
          <input
            type={showPassword ? "text" : "password"}
            bind:value={password}
            required
            autocomplete="current-password"
            placeholder="••••••••"
            class="min-w-0 flex-1 bg-transparent text-[15px] outline-none placeholder:text-text-secondary"
          />
          <button type="button" class="text-[13px] font-medium text-primary" onclick={() => (showPassword = !showPassword)}>
            {showPassword ? "Sembunyi" : "Tampil"}
          </button>
        </span>
      </label>
    </div>

    {#if error}
      <p role="alert" class="rounded-[14px] bg-danger-soft px-4 py-3 text-[13px] font-medium text-danger-text">{error}</p>
    {/if}

    <button
      type="submit"
      disabled={loading}
      class="bg-brand h-[52px] rounded-2xl text-base font-semibold text-white disabled:opacity-60"
    >
      {loading ? "Memproses…" : "Masuk"}
    </button>
  </form>
</main>
