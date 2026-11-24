// Shared class strings for DESIGN.md fields and buttons, so every form matches the student screens

export const field =
  "h-12 w-full rounded-[var(--radius-control)] border border-rule bg-raised px-3 text-[15px] text-ink placeholder:text-ink-3 focus:border-action focus:outline-none focus-visible:outline-2 focus-visible:outline-action";

export const label = "flex flex-col gap-1.5";
export const labelText = "text-sm font-semibold";

export const primary =
  "inline-flex h-12 items-center justify-center rounded-[var(--radius-control)] bg-action px-4 font-semibold text-action-ink transition-colors hover:bg-action-hover disabled:opacity-60";

export const secondary =
  "inline-flex h-12 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised px-4 font-semibold text-ink transition-colors hover:bg-sunken disabled:opacity-60";

export const destructive =
  "inline-flex h-12 items-center justify-center rounded-[var(--radius-control)] border border-rule bg-raised px-4 font-semibold text-absent-ink transition-colors hover:bg-absent-soft disabled:opacity-60";

export const textButton =
  "inline-flex h-11 items-center rounded-[var(--radius-control)] px-3 text-sm font-semibold text-action hover:bg-sunken";

export const alert = "rounded-[var(--radius-control)] bg-absent-soft p-3 text-sm font-semibold text-absent-ink";

export const empty = "rounded-[var(--radius-card)] border border-dashed border-rule p-6 text-center text-sm text-ink-2";
