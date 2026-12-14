// The device's position for a check-in, only for lessons whose room verifies location (needs_location)
import { buildPlatform, isDesktop, type BuildPlatform } from "./runtime";

export type Position = { latitude: number; longitude: number; accuracy: number };

// Where the OS keeps its location switch. Desktop builds read the system service, not a site permission.
const SYSTEM_SETTINGS: Record<BuildPlatform, string> = {
  linux: "Setelan sistem › Privasi › Lokasi",
  windows: "Setelan › Privasi & keamanan › Lokasi",
  macos: "System Settings › Privacy & Security › Location Services",
  android: "Setelan › Aplikasi › HadirKu › Izin › Lokasi",
  ios: "Pengaturan › HadirKu › Lokasi",
  unknown: "setelan lokasi sistem",
};

function permissionMessage() {
  if (isDesktop) {
    return `Akses lokasi ditolak. Izinkan lokasi di ${SYSTEM_SETTINGS[buildPlatform]}, lalu coba lagi`;
  }
  return "Akses lokasi untuk HadirKu ditolak. Izinkan lokasi di pengaturan aplikasi (Setelan › Aplikasi › HadirKu › Izin › Lokasi), lalu coba lagi";
}

function messageFor(code: number) {
  switch (code) {
    case 1:
      return permissionMessage();
    case 2:
      return isDesktop
        ? "Lokasi tidak tersedia. Aktifkan layanan lokasi di setelan sistem, sambungkan internet, lalu coba lagi"
        : "Lokasi tidak ditemukan. Nyalakan GPS lalu coba lagi";
    case 3:
      return "Lokasi terlalu lama didapat. Coba lagi";
    default:
      return "Lokasi tidak bisa dibaca";
  }
}

export function currentPosition(): Promise<Position> {
  return new Promise((resolve, reject) => {
    if (!("geolocation" in navigator)) {
      reject(new Error(isDesktop ? "Layanan lokasi tidak tersedia di perangkat ini" : "Perangkat ini tidak bisa membaca lokasi"));
      return;
    }
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => resolve({ latitude: coords.latitude, longitude: coords.longitude, accuracy: coords.accuracy }),
      (e) => reject(new Error(messageFor(e.code))),
      // Desktop fixes come from the OS location service and may need a little longer than GPS
      { enableHighAccuracy: true, timeout: isDesktop ? 20000 : 15000, maximumAge: 0 },
    );
  });
}

// Body for POST /attendances
export async function checkInBody(lesson: { id: number; needs_location?: boolean }) {
  return JSON.stringify({ schedule_id: lesson.id, ...(lesson.needs_location ? await currentPosition() : {}) });
}
