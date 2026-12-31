/* GTK 3 in the colours of the theme, over Adwaita. Loaded by ~/.config/gtk-3.0/gtk.css.
   A program that was open keeps what it had until it is opened again. */
@define-color skerry_accent {{ accent }};
@define-color skerry_accent_text {{ background }};
@define-color skerry_bg {{ background }};
@define-color skerry_fg {{ foreground }};
@define-color skerry_page {{ mix background dark_background 60% }};
@define-color skerry_bar {{ mix background foreground 4% }};
@define-color skerry_side {{ mix background foreground 5% }};
@define-color skerry_raised {{ mix background foreground 9% }};
@define-color skerry_line {{ mix background foreground 15% }};
@define-color skerry_dim {{ mix background foreground 58% }};

@define-color theme_bg_color @skerry_bg;
@define-color theme_fg_color @skerry_fg;
@define-color theme_base_color @skerry_page;
@define-color theme_text_color @skerry_fg;
@define-color theme_selected_bg_color @skerry_accent;
@define-color theme_selected_fg_color @skerry_accent_text;
@define-color theme_unfocused_bg_color @skerry_bg;
@define-color theme_unfocused_fg_color @skerry_fg;
@define-color theme_unfocused_base_color @skerry_page;
@define-color theme_unfocused_text_color @skerry_fg;
@define-color theme_unfocused_selected_bg_color @skerry_accent;
@define-color theme_unfocused_selected_fg_color @skerry_accent_text;
@define-color insensitive_bg_color @skerry_bg;
@define-color insensitive_fg_color @skerry_dim;
@define-color insensitive_base_color @skerry_bg;
@define-color borders @skerry_line;
@define-color unfocused_borders @skerry_line;
@define-color warning_color {{ yellow }};
@define-color error_color {{ red }};
@define-color success_color {{ green }};
@define-color content_view_bg @skerry_page;

/* ---- surfaces */
window.background, .background { background-color: @skerry_bg; color: @skerry_fg; }
window.csd > decoration { border-radius: 12px; }
window.csd.background { border-radius: 0 0 12px 12px; }
window.csd > .titlebar { border-radius: 12px 12px 0 0; }
window.maximized, window.fullscreen, window.tiled, window.maximized > .titlebar, window.tiled > .titlebar, window.maximized > decoration, window.tiled > decoration { border-radius: 0; }
.view, .view:backdrop, iconview, textview text, treeview.view, list, flowbox, .content-view { background-color: @skerry_page; color: @skerry_fg; }
.view:disabled, textview text:disabled { background-color: @skerry_bg; color: @skerry_dim; }
stackswitcher, notebook > stack:not(:only-child), frame > border { border-color: @skerry_line; }
notebook > stack:not(:only-child) { background-color: @skerry_page; }
separator, paned > separator { background-color: @skerry_line; }
paned > separator { background-image: none; }

headerbar, .titlebar:not(headerbar), headerbar:backdrop { background: @skerry_bar; border-color: @skerry_line; box-shadow: none; color: @skerry_fg; }
.titlebar headerbar { background: transparent; }
headerbar .title { color: @skerry_fg; }
headerbar .subtitle, .dim-label { color: @skerry_dim; }
toolbar, .inline-toolbar, searchbar > revealer > box, .search-bar, actionbar > revealer > box, statusbar { background: @skerry_bar; border-color: @skerry_line; }
menubar, .menubar { background: @skerry_bar; color: @skerry_fg; box-shadow: inset 0 -1px @skerry_line; }
.sidebar, placessidebar list, stacksidebar list, .sidebar:backdrop { background-color: @skerry_side; border-color: @skerry_line; }
.sidebar list, .sidebar .view { background-color: transparent; }

menu, .menu, .context-menu, popover.background, popover.background:backdrop { background-color: @skerry_raised; color: @skerry_fg; border-color: @skerry_line; }
popover.background > *, popover .view, popover list { background-color: transparent; }
menu menuitem, menubar > menuitem { color: @skerry_fg; }
menuitem accelerator { color: @skerry_dim; }
menu menuitem:hover, menubar > menuitem:hover, popover modelbutton:hover { background: alpha(@skerry_fg, 0.11); color: @skerry_fg; box-shadow: none; }
menu separator { background-color: @skerry_line; }
tooltip, tooltip.background { background-color: @skerry_raised; border: 1px solid @skerry_line; }
tooltip * { background-color: transparent; color: @skerry_fg; }

/* ---- controls */
button, headerbar button, combobox button.combo, spinbutton:not(.vertical), entry {
  background: alpha(@skerry_fg, 0.075); border-color: transparent; box-shadow: none; text-shadow: none; -gtk-icon-shadow: none; color: @skerry_fg;
}
button { border-radius: 8px; }
entry, spinbutton:not(.vertical) { border-radius: 8px; background: alpha(@skerry_fg, 0.06); border-color: alpha(@skerry_fg, 0.12); caret-color: @skerry_accent; }
button:hover { background: alpha(@skerry_fg, 0.13); }
button:active, button:checked, headerbar button:checked { background: alpha(@skerry_fg, 0.2); color: @skerry_fg; }
button:disabled, entry:disabled, button:disabled:checked { background: alpha(@skerry_fg, 0.04); color: @skerry_dim; }
button.flat, button.titlebutton, headerbar button.titlebutton, spinbutton button, tab button, scrollbar button, calendar.button, button.link, modelbutton.flat { background: transparent; border-color: transparent; box-shadow: none; }
toolbar button, .toolbar button, spinbutton:not(.vertical) entry { background: transparent; border-color: transparent; box-shadow: none; }
toolbar button:hover, toolbar button:checked, toolbar button:active { background: alpha(@skerry_fg, 0.13); }
button.flat:hover, headerbar button.titlebutton:hover, spinbutton button:hover, tab button:hover { background: alpha(@skerry_fg, 0.11); }
button.flat:checked, button.flat:active { background: alpha(@skerry_fg, 0.17); }
.linked:not(.vertical) > button:not(:first-child):not(:last-child), .linked:not(.vertical) > entry:not(:first-child):not(:last-child) { border-radius: 0; }
.linked:not(.vertical) > button:first-child:not(:only-child), .linked:not(.vertical) > entry:first-child:not(:only-child) { border-top-right-radius: 0; border-bottom-right-radius: 0; }
.linked:not(.vertical) > button:last-child:not(:only-child), .linked:not(.vertical) > entry:last-child:not(:only-child) { border-top-left-radius: 0; border-bottom-left-radius: 0; }
entry:focus, spinbutton:not(.vertical):focus { border-color: @skerry_accent; box-shadow: inset 0 0 0 1px @skerry_accent; }
entry progress { border-color: @skerry_accent; }
button.suggested-action, button.suggested-action:hover, button.default { background: @skerry_accent; color: @skerry_accent_text; }
button.suggested-action:hover { background: mix(@skerry_accent, @skerry_fg, 0.12); }
button.suggested-action:disabled { background: alpha(@skerry_accent, 0.35); color: @skerry_dim; }
button.destructive-action { background: {{ red }}; color: @skerry_bg; }
button.destructive-action:hover { background: mix({{ red }}, @skerry_fg, 0.12); }
button.link, button.link > label, label link:link, *:link { color: mix(@skerry_accent, @skerry_fg, 0.14); }
*:visited { color: mix(@skerry_accent, @skerry_fg, 0.35); }

check, radio { background: alpha(@skerry_fg, 0.07); border-color: alpha(@skerry_fg, 0.28); box-shadow: none; -gtk-icon-shadow: none; color: transparent; }
check:checked, radio:checked, check:indeterminate, radio:indeterminate { background: @skerry_accent; border-color: @skerry_accent; color: @skerry_accent_text; }
check:disabled, radio:disabled { background: alpha(@skerry_fg, 0.04); border-color: alpha(@skerry_fg, 0.14); }
check:checked:disabled, radio:checked:disabled { background: alpha(@skerry_accent, 0.4); color: @skerry_bg; }
menu check, menu radio, menu check:checked, menu radio:checked, treeview.view check:selected { background: transparent; border-color: transparent; color: @skerry_fg; }
switch { background: alpha(@skerry_fg, 0.2); border-color: transparent; color: transparent; }
switch:checked { background: @skerry_accent; border-color: transparent; color: transparent; }
switch slider, switch:checked slider { background: #ffffff; border-color: transparent; box-shadow: 0 1px 2px rgba(0, 0, 0, 0.3); }
switch:disabled { background: alpha(@skerry_fg, 0.1); }
scale trough, progressbar trough, levelbar trough { background: alpha(@skerry_fg, 0.15); border-color: transparent; }
scale highlight, progressbar progress, levelbar block.filled { background: @skerry_accent; border-color: transparent; }
levelbar block.empty { background: transparent; border-color: transparent; }
scale:not(.marks-before):not(.marks-after) slider { background: #ffffff; border-color: rgba(0, 0, 0, 0.16); box-shadow: 0 1px 2px rgba(0, 0, 0, 0.25); }
spinner { color: @skerry_accent; }

/* ---- what is chosen */
.view:selected, .view text selection, iconview:selected, flowbox flowboxchild:selected, textview text selection, label selection, entry selection, treeview.view:selected, calendar:selected, .cell:selected { background-color: @skerry_accent; color: @skerry_accent_text; }
row:selected, .sidebar row:selected { background-color: alpha(@skerry_accent, 0.24); color: @skerry_fg; }
row:selected label, row:selected image { color: @skerry_fg; }
row.activatable:hover { background-color: alpha(@skerry_fg, 0.06); }
row.activatable:selected:hover { background-color: alpha(@skerry_accent, 0.32); }
.rubberband, rubberband { background-color: alpha(@skerry_accent, 0.22); border-color: @skerry_accent; }
treeview.view header button { background: @skerry_bar; border-color: @skerry_line; border-radius: 0; color: @skerry_dim; }
treeview.view header button:hover { color: @skerry_fg; }

notebook > header { background-color: @skerry_bar; border-color: @skerry_line; }
notebook > header > tabs > tab { color: @skerry_dim; }
notebook > header > tabs > tab:hover { color: @skerry_fg; box-shadow: none; }
notebook > header > tabs > tab:checked { color: @skerry_fg; box-shadow: inset 0 -3px @skerry_accent; background-color: transparent; }
scrollbar { background-color: transparent; border-color: transparent; }
scrollbar slider { background-color: alpha(@skerry_fg, 0.32); }
scrollbar slider:hover { background-color: alpha(@skerry_fg, 0.5); }
infobar > revealer > box { background-color: @skerry_raised; border-color: @skerry_line; }
infobar.warning > revealer > box { background-color: mix(@skerry_bg, {{ yellow }}, 0.24); }
infobar.error > revealer > box { background-color: mix(@skerry_bg, {{ red }}, 0.24); }
