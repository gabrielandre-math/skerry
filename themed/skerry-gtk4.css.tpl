/* GTK 4 and libadwaita in the colours of the theme. Loaded by ~/.config/gtk-4.0/gtk.css.
   A program that was open keeps what it had until it is opened again. */
:root {
  --skerry-raised: {{ mix background foreground 9% }};
  --skerry-bar: {{ mix background foreground 4% }};
  --skerry-side: {{ mix background foreground 5% }};
  --skerry-page: {{ dark_background }};
  --skerry-card: color-mix(in srgb, {{ foreground }} 7%, transparent);

  --accent-bg-color: {{ accent }};
  /* Black or white, whichever reads on the accent. */
  --accent-fg-color: oklch(from var(--accent-bg-color) clamp(0.16, calc((0.72 - l) * 1000), 1) 0 h);
  --accent-color: {{ mix accent foreground 14% }};

  --destructive-bg-color: {{ red }};
  --destructive-fg-color: oklch(from var(--destructive-bg-color) clamp(0.16, calc((0.68 - l) * 1000), 1) 0 h);
  --destructive-color: {{ mix red foreground 12% }};
  --error-bg-color: {{ red }};
  --error-fg-color: oklch(from var(--error-bg-color) clamp(0.16, calc((0.68 - l) * 1000), 1) 0 h);
  --error-color: {{ mix red foreground 12% }};
  --success-bg-color: {{ green }};
  --success-fg-color: oklch(from var(--success-bg-color) clamp(0.16, calc((0.68 - l) * 1000), 1) 0 h);
  --success-color: {{ mix green foreground 12% }};
  --warning-bg-color: {{ yellow }};
  --warning-fg-color: oklch(from var(--warning-bg-color) clamp(0.16, calc((0.68 - l) * 1000), 1) 0 h);
  --warning-color: {{ mix yellow foreground 12% }};

  --window-bg-color: {{ background }};
  --window-fg-color: {{ foreground }};
  --view-bg-color: var(--skerry-page);
  --view-fg-color: {{ foreground }};
  --headerbar-bg-color: var(--skerry-bar);
  --headerbar-fg-color: {{ foreground }};
  --headerbar-border-color: {{ foreground }};
  --headerbar-backdrop-color: {{ background }};
  --sidebar-bg-color: var(--skerry-side);
  --sidebar-fg-color: {{ foreground }};
  --sidebar-backdrop-color: var(--skerry-side);
  --secondary-sidebar-bg-color: var(--skerry-bar);
  --secondary-sidebar-fg-color: {{ foreground }};
  --secondary-sidebar-backdrop-color: var(--skerry-bar);
  --card-bg-color: var(--skerry-card);
  --card-fg-color: {{ foreground }};
  --overview-bg-color: var(--skerry-side);
  --overview-fg-color: {{ foreground }};
  --active-toggle-bg-color: color-mix(in srgb, {{ foreground }} 20%, transparent);
  --active-toggle-fg-color: {{ foreground }};
  --dialog-bg-color: var(--skerry-raised);
  --dialog-fg-color: {{ foreground }};
  --popover-bg-color: var(--skerry-raised);
  --popover-fg-color: {{ foreground }};
  --thumbnail-bg-color: var(--skerry-raised);
  --thumbnail-fg-color: {{ foreground }};
}
@media (prefers-color-scheme: light) {
  :root {
    --skerry-raised: color-mix(in srgb, {{ background }} 25%, white);
    --skerry-bar: {{ background }};
    --skerry-side: {{ dark_background }};
    --skerry-page: color-mix(in srgb, {{ background }} 35%, white);
    --skerry-card: color-mix(in srgb, {{ background }} 25%, white);
    --active-toggle-bg-color: white;
  }
}

/* Programs of GTK 4 without libadwaita read these names. */
@define-color accent_color {{ accent }};
@define-color accent_bg_color {{ accent }};
@define-color window_bg_color {{ background }};
@define-color window_fg_color {{ foreground }};
@define-color view_bg_color {{ dark_background }};
@define-color view_fg_color {{ foreground }};
@define-color theme_bg_color {{ background }};
@define-color theme_fg_color {{ foreground }};
@define-color theme_base_color {{ dark_background }};
@define-color theme_text_color {{ foreground }};
@define-color theme_selected_bg_color {{ accent }};
@define-color borders {{ mix background foreground 16% }};
