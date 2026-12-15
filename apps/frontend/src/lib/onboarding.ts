// Whether this device has already seen the intro screens
export class Onboarding {
  get done() {
    try {
      return localStorage.getItem("onboarded") === "1";
    } catch {
      return false;
    }
  }

  finish() {
    try {
      localStorage.setItem("onboarded", "1");
    } catch {
      // Storage blocked: onboarding shows again next visit
    }
  }

  reset() {
    try {
      localStorage.removeItem("onboarded");
    } catch {
      // Storage blocked
    }
  }
}

export const onboarding = new Onboarding();
