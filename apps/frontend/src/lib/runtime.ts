// HadirKu is packaged by Tauri as a desktop or mobile app. There is no web build.
export type BuildTarget = "desktop" | "mobile";
export type BuildPlatform = "linux" | "windows" | "macos" | "android" | "ios" | "unknown";

export const isTauri = typeof window !== "undefined" && "__TAURI_INTERNALS__" in window;

function detectPlatform(): BuildPlatform {
  if (typeof navigator === "undefined") return "unknown";
  const ua = navigator.userAgent;
  if (/android/i.test(ua)) return "android";
  if (/iphone|ipad|ipod/i.test(ua)) return "ios";
  if (/windows/i.test(ua)) return "windows";
  if (/macintosh|mac os x/i.test(ua)) return "macos";
  if (/linux|x11/i.test(ua)) return "linux";
  return "unknown";
}

export const buildPlatform: BuildPlatform = detectPlatform();

export const buildTarget: BuildTarget =
  buildPlatform === "android" || buildPlatform === "ios" ? "mobile" : "desktop";

export const isDesktop = buildTarget === "desktop";
export const isMobile = buildTarget === "mobile";

const PLATFORM_LABEL: Record<BuildPlatform, string> = {
  linux: "Linux",
  windows: "Windows",
  macos: "macOS",
  android: "Android",
  ios: "iOS",
  unknown: "tidak dikenal",
};

// Which build is running, for code that needs the target rather than a constant.
export function currentBuildTarget(): BuildTarget {
  return buildTarget;
}

// "Desktop · Linux" or "Mobile · Android", for settings and build-specific copy.
export function buildLabel(): string {
  const target = currentBuildTarget() === "desktop" ? "Desktop" : "Mobile";
  return `${target} · ${PLATFORM_LABEL[buildPlatform]}`;
}

// Open documentation or a map in the system handler instead of navigating the app window.
export async function openExternal(url: string): Promise<void> {
  if (isTauri) {
    const { openUrl } = await import("@tauri-apps/plugin-opener");
    await openUrl(url);
    return;
  }
  window.open(url, "_blank", "noopener,noreferrer");
}
