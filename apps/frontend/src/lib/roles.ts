import { goto } from "$app/navigation";
import { session, type Role } from "./api";

// The first screen for each kind of account
export function homeFor(roles: Role[] | undefined) {
  if (!roles?.length || roles.includes("student")) return "/beranda";
  if (roles.includes("teacher") || roles.includes("homeroom")) return "/guru";
  if (roles.includes("admin") || roles.includes("staff")) return "/admin";
  return "/beranda";
}

export const hasRole = (role: Role) => session.user?.roles?.includes(role) ?? false;

// Sends the user to login, or to their own home, when they lack `role`; returns false in that case
export function requireRole(...roles: Role[]) {
  const user = session.user;
  if (!session.signedIn || !user) {
    goto("/login", { replaceState: true });
    return false;
  }
  if (!roles.some((r) => user.roles?.includes(r))) {
    goto(homeFor(user.roles), { replaceState: true });
    return false;
  }
  return true;
}
