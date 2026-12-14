import { session } from "$lib/api";

export type NavItem = { href: string; label: string; match: (path: string) => boolean };

// Teacher tabs; "Wali kelas" only for a homeroom teacher
export function teacherNav(): NavItem[] {
  const roles = session.user?.roles ?? [];
  return [
    { href: "/guru", label: "Hari ini", match: (p) => p === "/guru" || p.startsWith("/guru/pelajaran") },
    { href: "/guru/pengajuan", label: "Pengajuan", match: (p) => p.startsWith("/guru/pengajuan") },
    { href: "/pesan", label: "Pesan", match: (p) => p.startsWith("/pesan") },
    { href: "/guru/rekap", label: "Rekap", match: (p) => p.startsWith("/guru/rekap") },
    ...(roles.includes("homeroom") ? [{ href: "/guru/wali", label: "Wali kelas", match: (p: string) => p.startsWith("/guru/wali") }] : []),
    { href: "/guru/saya", label: "Saya", match: (p) => p.startsWith("/guru/saya") },
  ];
}
