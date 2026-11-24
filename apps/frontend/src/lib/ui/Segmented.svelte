<script lang="ts" generics="T extends string">
  // Native radio group styled as a segmented control: arrow keys, focus and screen readers work for free
  let {
    label,
    options,
    value = $bindable(),
  }: { label: string; options: { value: T; label: string }[]; value: T } = $props();
</script>

<fieldset class="flex min-w-0 gap-1 overflow-x-auto rounded-[var(--radius-control)] bg-sunken p-1">
  <legend class="sr-only">{label}</legend>
  {#each options as option (option.value)}
    <label
      class="relative flex h-10 min-w-fit flex-1 items-center justify-center rounded-[6px] px-3 text-sm font-semibold whitespace-nowrap transition-colors duration-150 has-checked:bg-raised has-checked:text-ink has-focus-visible:outline-2 has-focus-visible:outline-action text-ink-2 hover:text-ink"
    >
      <input type="radio" class="sr-only" value={option.value} bind:group={value} />
      {option.label}
    </label>
  {/each}
</fieldset>
