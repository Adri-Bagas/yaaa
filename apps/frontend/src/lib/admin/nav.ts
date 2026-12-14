export type AdminIconName =
  | "dashboard"
  | "calendar"
  | "classes"
  | "clock"
  | "book"
  | "users"
  | "teacher"
  | "room"
  | "shield"
  | "message";

export type AdminNavItem = {
  slug: string;
  href: string;
  label: string;
  icon: AdminIconName;
  description: string;
};

export type AdminNavGroup = {
  heading: string;
  items: AdminNavItem[];
};

export const ADMIN_NAV_GROUPS: AdminNavGroup[] = [
  {
    heading: "Ringkasan",
    items: [
      {
        slug: "",
        href: "/admin",
        label: "Dashboard",
        icon: "dashboard",
        description: "Ringkasan data sekolah & aktivitas terkini",
      },
    ],
  },
  {
    heading: "Akademik",
    items: [
      {
        slug: "tahun-ajaran",
        href: "/admin/tahun-ajaran",
        label: "Tahun ajaran",
        icon: "calendar",
        description: "Kelola periode tahun ajaran aktif",
      },
      {
        slug: "kelas",
        href: "/admin/kelas",
        label: "Kelas",
        icon: "classes",
        description: "Rombongan belajar, wali kelas & anggota",
      },
      {
        slug: "jadwal",
        href: "/admin/jadwal",
        label: "Jadwal",
        icon: "clock",
        description: "Jadwal pelajaran per kelas & hari",
      },
      {
        slug: "kehadiran",
        href: "/admin/kehadiran",
        label: "Kehadiran",
        icon: "calendar",
        description: "Rekap kehadiran sekolah per kelas & mata pelajaran",
      },
      {
        slug: "mapel",
        href: "/admin/mapel",
        label: "Mata pelajaran",
        icon: "book",
        description: "Daftar mata pelajaran & tingkat kelas",
      },
    ],
  },
  {
    heading: "SDM & Fasilitas",
    items: [
      {
        slug: "siswa",
        href: "/admin/siswa",
        label: "Siswa",
        icon: "users",
        description: "Data siswa & pembuatan akun siswa",
      },
      {
        slug: "guru",
        href: "/admin/guru",
        label: "Guru",
        icon: "teacher",
        description: "Data guru, beban mengajar & akun guru",
      },
      {
        slug: "staff",
        href: "/admin/staff",
        label: "Staff",
        icon: "shield",
        description: "Data tenaga kependidikan & akun TU",
      },
      {
        slug: "ruang",
        href: "/admin/ruang",
        label: "Ruang",
        icon: "room",
        description: "Ruang kelas, gedung & titik koordinat absen",
      },
    ],
  },
  {
    heading: "Komunikasi",
    items: [
      {
        slug: "pesan",
        href: "/pesan",
        label: "Pesan & Laporan",
        icon: "message",
        description: "Pengumuman sekolah, diskusi kehadiran & laporan keamanan",
      },
    ],
  },
  {
    heading: "Sistem",
    items: [
      {
        slug: "akun",
        href: "/admin/akun",
        label: "Akun",
        icon: "shield",
        description: "Manajemen akun pengguna, sandi & status aktif",
      },
    ],
  },
];

export const ADMIN_NAV_ITEMS: AdminNavItem[] = ADMIN_NAV_GROUPS.flatMap((g) => g.items);

// Staff (TU without account control) see every section except account
// management. Admin keeps the full menu.
export function adminNavFor(canManageAccounts: boolean): AdminNavGroup[] {
  return ADMIN_NAV_GROUPS.map((group) => ({
    ...group,
    items: group.items.filter((item) => canManageAccounts || item.slug !== "akun"),
  })).filter((group) => group.items.length > 0);
}

export function findAdminNav(pathname: string): AdminNavItem {
  const clean = pathname.replace(/\/+$/, "") || "/admin";
  if (clean === "/admin") return ADMIN_NAV_ITEMS[0];
  return (
    ADMIN_NAV_ITEMS.find((item) => item.slug !== "" && clean.startsWith(item.href)) ??
    ADMIN_NAV_ITEMS[0]
  );
}
