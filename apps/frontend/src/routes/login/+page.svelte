<script lang="ts">
  import { goto } from "$app/navigation";
  import { ApiError, client } from "$lib/api";
  import { DeviceLoginError } from "$lib/device-login";
  import { onboarding } from "$lib/onboarding";
  import { homeFor } from "$lib/roles";
  import Icon from "$lib/ui/Icon.svelte";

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
      const user = await client.login(email, password);
      onboarding.finish();
      goto(homeFor(user.roles), { replaceState: true });
    } catch (e) {
      if (e instanceof DeviceLoginError) {
        error = e.message;
      } else if (e instanceof ApiError && e.codes.includes("invalid_credentials")) {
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

<header class="bg-band px-5 pt-[calc(var(--safe-top)+16px)] pb-10 text-band-ink">
  <div class="mx-auto max-w-[390px]">
    <div class="flex items-center gap-2">
      <button
        type="button"
        aria-label="Kembali"
        onclick={() => history.back()}
        class="-ml-2.5 flex size-11 shrink-0 items-center justify-center rounded-full transition-colors hover:bg-white/10"
      >
        <Icon name="back" size={22} />
      </button>
      <span class="text-sm font-bold text-band-ink-2">HadirKu</span>
    </div>
    <h1 class="mt-4 text-[24px] leading-tight font-bold">Masuk ke HadirKu</h1>
    <p class="mt-1 text-sm text-band-ink-2">Pakai akun yang diberikan sekolah</p>
  </div>
</header>

<main class="mx-auto max-w-[430px] px-5 pb-12">
  <div class="-mt-5 rounded-[var(--radius-card)] border border-rule bg-raised p-5 shadow-[var(--shadow-card)]">
    <form class="flex flex-col gap-4" onsubmit={login}>
      <div class="flex flex-col gap-1.5">
        <label for="login-email" class="text-sm font-semibold text-ink">Email</label>
        <div class="flex h-12 items-center gap-2.5 rounded-[var(--radius-control)] border border-rule bg-raised px-3 focus-within:border-action focus-within:outline-2 focus-within:outline-action">
          <Icon name="mail" size={18} class="shrink-0 text-ink-3" />
          <input
            id="login-email"
            name="email"
            type="email"
            bind:value={email}
            required
            autocomplete="username"
            inputmode="email"
            spellcheck="false"
            enterkeyhint="next"
            placeholder="nama@sekolah.sch.id"
            class="min-w-0 flex-1 bg-transparent text-[15px] text-ink placeholder:text-ink-3 outline-none"
          />
        </div>
      </div>

      <div class="flex flex-col gap-1.5">
        <label for="login-password" class="text-sm font-semibold text-ink">Kata sandi</label>
        <div class="flex h-12 items-center gap-2.5 rounded-[var(--radius-control)] border border-rule bg-raised pl-3 focus-within:border-action focus-within:outline-2 focus-within:outline-action">
          <Icon name="lock" size={18} class="shrink-0 text-ink-3" />
          <input
            id="login-password"
            name="password"
            type={showPassword ? "text" : "password"}
            bind:value={password}
            required
            autocomplete="current-password"
            enterkeyhint="done"
            placeholder="Masukkan kata sandi"
            class="min-w-0 flex-1 bg-transparent text-[15px] text-ink placeholder:text-ink-3 outline-none"
          />
          <button
            type="button"
            aria-pressed={showPassword}
            aria-label={showPassword ? "Sembunyikan kata sandi" : "Tampilkan kata sandi"}
            class="flex h-full min-w-11 shrink-0 items-center justify-center rounded-r-[var(--radius-control)] px-3 text-ink-2 transition-colors hover:bg-sunken hover:text-ink"
            onclick={() => (showPassword = !showPassword)}
          >
            <Icon name={showPassword ? "eye-off" : "eye"} size={18} />
          </button>
        </div>
      </div>

      {#if error}
        <p role="alert" class="flex items-start gap-2 rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink">
          <Icon name="alert" size={18} class="mt-0.5 shrink-0" />
          <span>{error}</span>
        </p>
      {/if}

      <button
        type="submit"
        disabled={loading}
        class="mt-1 inline-flex h-12 items-center justify-center gap-2 rounded-[var(--radius-control)] bg-action px-4 font-semibold text-action-ink transition-colors hover:bg-action-hover disabled:opacity-60"
      >
        <Icon name="login" size={18} />
        <span>{loading ? "Memeriksa…" : "Masuk"}</span>
      </button>
    </form>
  </div>

  <p class="mt-4 text-center text-xs leading-relaxed text-ink-3">
    Lupa kata sandi? Minta wali kelas atau Tata Usaha mengatur ulang akunmu.
  </p>
</main>
