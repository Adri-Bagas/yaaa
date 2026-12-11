// Light or dark, remembered on this device
export class Theme {
  #dark = $state(false);

  constructor() {
    try {
      this.#dark = localStorage.getItem("theme") === "dark";
    } catch {
      // Storage blocked: start light
    }
  }

  get dark() {
    return this.#dark;
  }

  set dark(dark: boolean) {
    this.#dark = dark;
    this.apply();
    try {
      localStorage.setItem("theme", dark ? "dark" : "light");
    } catch {
      // Storage blocked: the theme still applies for this visit
    }
  }

  apply() {
    document.documentElement.classList.toggle("dark", this.#dark);
  }
}

export const theme = new Theme();
