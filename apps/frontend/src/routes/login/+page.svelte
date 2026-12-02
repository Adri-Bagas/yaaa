<script lang="ts">
  import { goto } from "$app/navigation";
  import { ApiError, getMe, session } from "$lib/api";
  import { DeviceLoginError, loginDevice } from "$lib/device-login";
  import PageHeader from "$lib/PageHeader.svelte";
  import { finishOnboarding } from "$lib/onboarding";
  import { homeFor } from "$lib/roles";

  let email = $state("");
  let password = $state("");
  let showPassword = $state(false);
  let error = $state("");
  let loading = $state(false);

  async function login(event: SubmitEvent) {
    event.preventDefault();
    if (loading) return;
    error = "";
    loading = true;
    try {
      const { token } = await loginDevice(email, password);
      const user = await getMe(token);
      session.save(token, user);
      finishOnboarding();
      goto(homeFor(user.roles), { replaceState: true });
    } catch (e) {
      if (e instanceof DeviceLoginError) {
        error = e.message;
      } else if (e instanceof ApiError && e.message === "invalid_credentials") {
        error = "Email atau kata sandi salah. Periksa lagi, atau minta wali kelas mengatur ulang kata sandimu";
      } else if (e instanceof ApiError && e.status === 409) {
        error = "Akun ini terdaftar di perangkat lain. Masuk dari perangkat itu atau minta TU mereset perangkatmu.";
      } else {
        error = "Belum bisa masuk. Coba lagi sebentar lagi.";
      }
    } finally {
      loading = false;
    }
  }
</script>

<svelte:head><title>Masuk · HadirKu</title></svelte:head>

<PageHeader title="Masuk ke HadirKu" sub="Pakai akun yang diberikan sekolah" />

<main class="mx-auto max-w-[430px] px-5 pt-6 pb-12">
  <form class="flex flex-col gap-5" onsubmit={login}>
    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Email</span>
      <input
        type="email"
        bind:value={email}
        required
        autocomplete="username"
        inputmode="email"
        placeholder="nama@sekolah.sch.id"
        class="h-12 rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-[15px] placeholder:text-ink-3 focus:border-action focus:outline-none focus-visible:outline-2 focus-visible:outline-action"
      />
    </label>

    <label class="flex flex-col gap-1.5">
      <span class="text-sm font-semibold">Kata sandi</span>
      <span class="flex h-12 items-center rounded-[var(--radius-control)] border border-rule bg-raised pl-3 focus-within:border-action focus-within:outline-2 focus-within:outline-action">
        <input
          type={showPassword ? "text" : "password"}
          bind:value={password}
          required
          autocomplete="current-password"
          class="min-w-0 flex-1 bg-transparent text-[15px] outline-none"
        />
        <button
          type="button"
          aria-pressed={showPassword}
          class="h-full rounded-r-[var(--radius-control)] px-4 text-sm font-semibold text-action hover:bg-sunken"
          onclick={() => (showPassword = !showPassword)}
        >
          {showPassword ? "Sembunyikan" : "Tampilkan"}
        </button>
      </span>
    </label>

    {#if error}
      <p role="alert" class="rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">{error}</p>
    {/if}

    <button
      type="submit"
      disabled={loading}
      class="h-12 rounded-[var(--radius-control)] bg-action font-semibold text-action-ink transition-colors hover:bg-action-hover disabled:opacity-60"
    >
      {loading ? "Memeriksa…" : "Masuk"}
    </button>
  </form>
</main>
