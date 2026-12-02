const KEY = "onboarded";

export function onboarded() {
  try {
    return localStorage.getItem(KEY) === "1";
  } catch {
    return false;
  }
}

export function finishOnboarding() {
  try {
    localStorage.setItem(KEY, "1");
  } catch {
    // Storage blocked: onboarding shows again next visit
  }
}
