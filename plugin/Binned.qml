import Quickshell.Io

// Where the trash put what was just thrown into it, so that undoing can bring it back.
Process {
  id: binned
  property var gone: []
  signal found(var files)
  function look(paths) { if (running) return; gone = paths; running = true }
  command: ["bash", "-c", "d=${XDG_DATA_HOME:-$HOME/.local/share}/Trash; mapfile -t l < <(find \"$d/info\" -name '*.trashinfo' -printf '%T@\\t%p\\n' | sort -rn | head -n 400 | cut -f2-); for p; do for i in \"${l[@]}\"; do w=$(sed -n 's/^Path=//p' \"$i\"); printf -v w %b \"${w//%/\\\\x}\"; [[ $w == \"$p\" ]] && { n=${i##*/}; echo \"$d/files/${n%.trashinfo}\"; break; }; done; done", "bash"].concat(gone)
  // Only when every one of them was found: half of it back would be worse than none.
  stdout: StdioCollector { onStreamFinished: { var l = text.split("\n").filter(Boolean); if (l.length === binned.gone.length) binned.found(l) } }
}
