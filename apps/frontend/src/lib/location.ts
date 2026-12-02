// The phone's position for a check-in, only for lessons whose room verifies location (needs_location)
export type Position = { latitude: number; longitude: number; accuracy: number };

const MESSAGE: Record<number, string> = {
  1: "Akses lokasi untuk HadirKu ditolak. Izinkan lokasi di pengaturan ponsel (Aplikasi › HadirKu › Lokasi) atau di pengaturan situs browser, lalu geser lagi",
  2: "Lokasi tidak ditemukan. Nyalakan GPS lalu coba lagi",
  3: "Lokasi terlalu lama didapat. Coba lagi",
};

export function currentPosition(): Promise<Position> {
  return new Promise((resolve, reject) => {
    if (!("geolocation" in navigator)) return reject(new Error("Perangkat ini tidak bisa membaca lokasi"));
    navigator.geolocation.getCurrentPosition(
      ({ coords }) => resolve({ latitude: coords.latitude, longitude: coords.longitude, accuracy: coords.accuracy }),
      (e) => reject(new Error(MESSAGE[e.code] ?? "Lokasi tidak bisa dibaca")),
      { enableHighAccuracy: true, timeout: 15000, maximumAge: 0 },
    );
  });
}

// Body for POST /attendances
export async function checkInBody(lesson: { id: number; needs_location?: boolean }) {
  return JSON.stringify({ schedule_id: lesson.id, ...(lesson.needs_location ? await currentPosition() : {}) });
}
