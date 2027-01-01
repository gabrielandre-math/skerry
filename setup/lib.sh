# What install, uninstall and doctor share. Loaded by them, never run by itself.
name=skerry title=Skerry id=io.github.gabrielandre-math.skerry
omarchy=${OMARCHY_PATH:-/usr/share/omarchy}
export OMARCHY_PATH=$omarchy             # not set when one comes in through ssh
config=$HOME/.config
own=$config/omarchy/$name                 # settings and the Hyprland files
share=$HOME/.local/share/$name            # windows and programs
state=$HOME/.local/state/$name
cache=$HOME/.cache/$name
bin=$HOME/.local/bin
plugins=$config/omarchy/plugins
kept=$state/install                       # what was here before, and what was added
command=$bin/$name

bold=$'\e[1m' dim=$'\e[2m' red=$'\e[31m' green=$'\e[32m' yellow=$'\e[33m' plain=$'\e[0m'
[[ -t 1 && -z ${NO_COLOR:-} ]] || bold= dim= red= green= yellow= plain=
head_() { printf '\n%s%s%s\n' "$bold" "$*" "$plain"; }
say() { printf '  %s\n' "$*"; }
warn() { printf '  %s%s%s\n' "$yellow" "$*" "$plain"; }
die() { printf '%s%s%s\n' "$red" "$*" "$plain" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }
short() { printf '%s' "${1/#"$HOME"/\~}"; }

# A yes or no question. With --yes the answer is the one given as second argument ("y" when missing).
ask() {
  local usual=${2:-y} answer
  if [[ -n ${yes:-} ]]; then [[ $usual == y ]]; return; fi
  [[ -t 0 ]] || die "There is nobody to ask. Run it in a terminal, or with --yes."
  if has gum; then
    if [[ $usual == y ]]; then gum confirm "$1"; else gum confirm --default=false "$1"; fi
    return
  fi
  read -rp "$1 [$([[ $usual == y ]] && echo Y/n || echo y/N)] " answer
  answer=${answer:-$usual}
  [[ ${answer,,} == y* ]]
}

# ---- the record: a copy of every file that was here before, and the names of the ones that were not
keep() { # file
  local at=${1#"$HOME"/}
  [[ -e $kept/before/$at || -L $kept/before/$at ]] && return
  grep -qxF -- "$at" "$kept/made" 2>/dev/null && return
  mkdir -p "$kept"
  if [[ -e $1 || -L $1 ]]; then
    mkdir -p "$(dirname "$kept/before/$at")"
    cp -pL -- "$1" "$kept/before/$at" # what a link leads to: it is the text that changes, never the link
  else
    folder "$(dirname "$1")"
    printf '%s\n' "$at" >>"$kept/made"
  fi
}
folder() { # makes a folder, and remembers each one that was not here
  local d=$1 new=()
  while [[ ! -d $d ]]; do new=("$d" "${new[@]}"); d=$(dirname "$d"); done
  mkdir -p "$1" "$kept"
  for d in "${new[@]}"; do [[ $d == "$state"* ]] || printf '%s\n' "${d#"$HOME"/}" >>"$kept/folders"; done
}
# Writes a file from the standard input, only when it says something else. A link stays a link.
write() {
  local new
  keep "$1"
  new=$(mktemp "$(dirname "$1")/.$name.XXXXXX")
  cat >"$new"
  if [[ -e $1 ]] && cmp -s "$new" "$1"; then rm -f "$new"; return; fi
  if [[ -L $1 ]]; then cat "$new" >"$1"; rm -f "$new"; return; fi
  if [[ -e $1 ]]; then chmod --reference="$1" "$new"; else chmod 644 "$new"; fi
  mv -f "$new" "$1"
}
place() { # source, target: one file of ours in a folder that is not ours
  write "$2" <"$1"
  [[ -x $1 ]] && chmod 755 "$2"
  return 0
}
# Copies a folder of ours over another one, touching only what differs: open windows read from there.
# What an earlier version put there and this one does not have goes away. A file that you put there stays.
mirror() { # source, target
  local from=$1 to=$2 at=${2#"$HOME"/} f
  folder "$to"
  while IFS= read -r -d '' f; do
    cmp -s "$from/$f" "$to/$f" && [[ ! -x $from/$f || -x $to/$f ]] && continue
    mkdir -p "$(dirname "$to/$f")"
    cp "$from/$f" "$to/$f.new" && mv -f "$to/$f.new" "$to/$f"
  done < <(cd "$from" && find . -type f -printf '%P\0')
  while IFS= read -r f; do
    [[ $f == "$at"/* && ! -e $from/${f#"$at"/} && -f $HOME/$f ]] || continue
    rm -f -- "$to/${f#"$at"/}" && rmdir --ignore-fail-on-non-empty "$(dirname "$HOME/$f")"
  done < <(cat "$kept/ours" 2>/dev/null)
  { grep -vF -- "$at/" "$kept/ours" 2>/dev/null; (cd "$from" && find . -type f -printf "$at/%P\n"); } >"$kept/ours.new" && mv -f "$kept/ours.new" "$kept/ours"
}
link() { # target, name
  keep "$2"
  ln -sfn -- "$1" "$2"
}

# ---- our lines in files that are not ours
# The text of a file without what we put there: lines that end in our mark, and blocks from "<mark> name ..." to "end name".
without() {
  awk -v n="$name" '
    inside { if ($0 ~ "end " n "( cards)?( \\*/)?$") inside = 0; next }
    $0 ~ "^(#|--|/\\*) " n "( cards)?:" { inside = 1; next }
    $0 ~ "(--|#) " n "$" { next }
    { print }' "$1"
}
same_json() { [[ -s $1 && -s $2 ]] && [[ $(jq -S . "$1" 2>/dev/null) == "$(jq -S . "$2" 2>/dev/null)" ]]; }

running() { [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]] && hyprctl version >/dev/null 2>&1; }
# The shell keeps the code it has read until it starts again, so an update is only seen after that. Nothing happens when the code is
# the same as last time, and it does not start again under a locked screen.
renew_shell() { # folders of code...
  local now; now=$(find "$@" -type f -not -path '*/.git/*' -print0 2>/dev/null | sort -z | xargs -0 cat | cksum)
  if [[ -n $again && $now != "$(cat "$kept/code" 2>/dev/null)" ]] && running; then
    omarchy-restart-shell >/dev/null 2>&1 || { say "To see what is new in the bar: omarchy restart shell"; return; }
  fi
  echo "$now" >"$kept/code"
}
version_of() { pacman -Q "$1" 2>/dev/null | awk '{ print $2 }'; }
older() { [[ $1 != "$2" && $(printf '%s\n' "$1" "$2" | sort -V | head -1) == "$1" ]]; } # a, b: is a older than b?
part() { grep -qx "$1" "$kept/parts" 2>/dev/null; }

# The person's bar with ours in it (with.json), and without (without.json): `skerry on` and `off` change one for the other.
our_bar() {
  jq --arg id "$id" '
    def ours: (.id // "") | . == $id or startswith($id + "-");
    # The dock, the information group and the menu bar say what these did.
    def replaced: (.id // "") | IN("omarchy.menu", "omarchy.workspaces", "omarchy.active-window", "omarchy.clock", "omarchy.spacer", "omarchy.media", "omarchy.indicators", "omarchy.system-update", "omarchy.tray");
    def piece($kind): { id: $id, kind: $kind };
    ([.bar.layout // {} | (.left, .centerBegin, .center, .centerEnd, .right, .tray) // [] | .[] | select((ours or replaced) | not)]) as $rest
    | .bar.background = "glassy" | .bar.position = "bottom"
    | .bar.layout = {
        left: [piece("glass") + { side: "left" }, piece("dots"), piece("pad") + { size: 8 }, piece("side")],
        centerBegin: [], center: [piece("apps")], centerEnd: [],
        right: [piece("glass") + { side: "right" }, { id: "omarchy.indicators" }, { id: "omarchy.system-update" }, { id: "omarchy.tray" }, piece("pad") + { size: 16 }],
        tray: $rest }
    | .dock.visibility = "off"
    | .plugins = ([.plugins // [] | .[] | select(ours | not)] + [{ id: ($id + "-display") }, { id: ($id + "-notices") }])
    | .disabledPlugins = ((.disabledPlugins // []) + ["omarchy.osd", "omarchy.notifications"] | unique)
    | .cloneSourceRestores = ((.cloneSourceRestores // []) + [$id + "-display", $id + "-notices"] | unique)' "$1"
}
# The lock screen: with ours in it, or with the one of Omarchy.
our_lock() { # file, on
  jq --arg lock "$id-lock" --arg on "$2" '
    if $on == "on" then
      .plugins = ([.plugins // [] | .[] | select(.id != $lock)] + [{ id: $lock }])
      | .disabledPlugins = ((.disabledPlugins // []) + ["omarchy.lock"] | unique)
      | .cloneSourceRestores = ((.cloneSourceRestores // []) + [$lock] | unique)
    elif any(.plugins // [] | .[]; .id == $lock) then
      .plugins |= map(select(.id != $lock)) | .disabledPlugins |= map(select(. != "omarchy.lock")) | .cloneSourceRestores |= map(select(. != $lock))
    else . end' "$1"
}
# Omarchy's menu with what ours adds to a line. Whoever already has another one in its place keeps it.
our_menu() { # file
  jq --arg menu "$id-menu" '
    if (.disabledPlugins // [] | index("omarchy.menu")) and (any(.plugins // [] | .[]; .id == $menu) | not) then . else
      .plugins = ([.plugins // [] | .[] | select(.id != $menu)] + [{ id: $menu }])
      | .disabledPlugins = ((.disabledPlugins // []) + ["omarchy.menu"] | unique)
      | .cloneSourceRestores = ((.cloneSourceRestores // []) + [$menu] | unique)
      # Its button, for a bar that has it.
      | if .bar.layout then .bar.layout |= map_values(if type == "array" then map(if type == "object" and .id == "omarchy.menu" then .id = $menu elif . == "omarchy.menu" then $menu else . end) else . end) else . end
    end' "$1"
}
# The same file with nothing of ours in it.
plain_bar() {
  jq --arg id "$id" '
    def ours: (if type == "object" then .id // "" else . end) | . == $id or startswith($id + "-");
    if .bar.layout then .bar.layout |= map_values(if type == "array" then map(select(ours | not)) else . end) else . end
    | if .plugins then .plugins |= map(select(ours | not)) else . end' "$1"
}
