#!/usr/bin/env bash
# PostToolUse hook: formats whitespace in the single .cs file Claude just edited.
# Claude Code sends the tool call as JSON on stdin; the path is tool_input.file_path.

# Quotes inside edited content are escaped (\"), so only the real key matches.
file=$(grep -oE '"file_path"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"' | head -n 1 \
  | sed -E 's/^"file_path"[[:space:]]*:[[:space:]]*"//; s/"$//; s/\\\\/\//g')

case "$file" in
  *.Designer.cs|*ModelSnapshot.cs) exit 0 ;;
  *.cs) ;;
  *) exit 0 ;;
esac
[ -f "$file" ] || exit 0

cd "$(dirname "$file")" || exit 1
name=./$(basename "$file")

# Prints lf, crlf or mixed.
line_endings() {
  local cr lf
  cr=$(tr -cd '\r' < "$name" | wc -c)
  lf=$(tr -cd '\n' < "$name" | wc -c)
  if [ "$cr" -eq 0 ]; then echo lf; elif [ "$cr" -eq "$lf" ]; then echo crlf; else echo mixed; fi
}
before=$(line_endings)

# --folder formats without loading the solution or needing a restore.
if ! output=$(dotnet format whitespace . --folder --include "$(basename "$file")" 2>&1); then
  echo "dotnet format failed for $file: $output" >&2
  exit 1 # non-blocking: reports the problem without stopping Claude
fi

# Unless .editorconfig sets end_of_line, dotnet format adds line breaks in the OS style.
# If that mixed the endings, go back to the style the file had.
if [ "$before" != mixed ] && [ "$(line_endings)" = mixed ]; then
  content=$(tr -d '\r' < "$name"; printf x) # x keeps trailing newlines
  content=${content%x}
  [ "$before" = crlf ] && content=${content//$'\n'/$'\r\n'}
  printf '%s' "$content" > "$name"
fi
