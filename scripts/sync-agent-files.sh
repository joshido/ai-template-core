#!/bin/sh
# Generate tool-specific copies of the Claude Code subagents:
#   .claude/agents/*.md -> .agents/agents/*.md (Antigravity CLI), .github/agents/*.agent.md (Copilot)
# Usage: sync-agent-files.sh [--check | --staged]
#   --check   exit 1 if a generated file is missing, stale or out of date (for CI)
#   --staged  read sources from the index and stage the results (for the pre-commit hook)
# Refuses to overwrite a generated file that was edited by hand.
set -eu

mode=${1:-}
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
script=scripts/sync-agent-files.sh
out=$(mktemp -d)
scratch=$(mktemp -d)
warn="$scratch/warn"
mkdir "$warn"
trap 'rm -rf "$out" "$scratch"' EXIT

# Print a source file from the index (--staged) or the working tree.
src() {
  if [ "$mode" = --staged ]; then git -C "$root" show ":$1"; else cat "$root/$1"; fi
}

# List agent sources, relative to the repo root.
agent_sources() {
  if [ "$mode" = --staged ]; then
    git -C "$root" ls-files -- '.claude/agents/*.md'
  else
    for f in "$root"/.claude/agents/*.md; do
      [ -e "$f" ] && echo ".claude/agents/${f##*/}"
    done
  fi
}

# Convert a Claude Code subagent (stdin) to another tool's format.
# Keeps name, description and tools (mapped to the target's tool names).
# The model comes from antigravity-model: or copilot-model: in the source; Claude's
# own model: is dropped. Without one, the target uses its default model.
convert_agent() { # $1 = antigravity | copilot, $2 = source path
  awk -v fmt="$1" -v source="$2" -v script="$script" '
    function trim(s) { gsub(/^[ \t"]+|[ \t"]+$/, "", s); return s }
    BEGIN {
      if (fmt == "antigravity") {
        map["Bash"] = "run_command"; map["Read"] = "read_file"
        map["Write"] = "write_file"; map["Edit"] = "edit_file"
        map["WebSearch"] = "search_web"
      } else {
        map["Bash"] = "execute"; map["Read"] = "read"
        map["Write"] = "edit"; map["Edit"] = "edit"
        map["Glob"] = "search"; map["Grep"] = "search"
        map["WebSearch"] = "web"; map["WebFetch"] = "web"
      }
    }
    fm < 2 && /^---[ \t]*$/ {
      if (++fm == 2) {
        print "---"
        for (i = 1; i <= n; i++) print keep[i]
        if (model != "") print "model: " model
        if (!hastools && fmt == "antigravity") tools = "Bash, Read, Write, Edit, WebSearch"
        if (tools != "") {
          count = split(tools, list, ",")
          line = ""
          for (i = 1; i <= count; i++) {
            t = trim(list[i])
            if (!(t in map)) { printf "%s: no %s equivalent for tool %s, skipped\n", source, fmt, t > "/dev/stderr"; continue }
            if (seen[map[t]]++) continue
            if (fmt == "antigravity") line = line "\n  - " map[t]
            else line = line (line == "" ? "" : ", ") "\"" map[t] "\""
          }
          if (fmt == "antigravity") { if (line != "") print "tools:" line }
          else print "tools: [" line "]"
        }
        print "---"
        print ""
        print "<!-- Generated from " source " by " script ". Edit that file instead. -->"
      }
      next
    }
    fm == 1 {
      if ($0 ~ /^(name|description):/) keep[++n] = $0
      else if ($0 ~ /^tools:/) { tools = substr($0, 7); hastools = 1 }
      else if ($0 ~ "^" fmt "-model:") { model = $0; sub(/^[a-z]+-model:[ \t]*/, "", model) }
      next
    }
    { print }
  '
}

# Reject agents Antigravity would skip or leave without tools, before writing anything.
invalid=0
for a in $(agent_sources); do
  m=$(src "$a" | awk '
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^antigravity-model:/ { sub(/^antigravity-model:/, ""); gsub(/^[ \t"]+|[ \t"]+$/, ""); print; exit }')
  case $m in
    ""|inherit|flash|pro) ;;
    *) echo "$a: antigravity-model must be inherit, flash or pro" >&2; invalid=1 ;;
  esac
  # A tools: line with no Antigravity tool would give the agent no tools at all.
  mappable=$(src "$a" | awk '
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^tools:/ {
      t = substr($0, 7); gsub(/[ \t"]/, "", t)
      if (t == "") exit
      n = split(t, list, ",")
      for (i = 1; i <= n; i++) if (list[i] ~ /^(Bash|Read|Write|Edit|WebSearch)$/) ok = 1
      print ok ? "yes" : "no"; exit
    }')
  if [ "$mappable" = no ]; then
    echo "$a: none of its tools map to Antigravity; add a mappable tool (Bash, Read, Write, Edit, WebSearch)" >&2
    invalid=1
  fi
done
[ $invalid = 0 ] || exit 1

# Build every generated file in $out.
mkdir -p "$out/.agents/agents" "$out/.github/agents"
for a in $(agent_sources); do
  name=${a##*/}
  src "$a" | convert_agent antigravity "$a" > "$out/.agents/agents/$name" 2> "$warn/.agents_agents_$name"
  src "$a" | convert_agent copilot "$a" > "$out/.github/agents/${name%.md}.agent.md" 2> "$warn/.github_agents_${name%.md}.agent.md"
done

# The source a generated file is built from.
source_of() {
  case $1 in
    .agents/agents/*) echo ".claude/agents/${1##*/}" ;;
    .github/agents/*) n=${1##*/}; echo ".claude/agents/${n%.agent.md}.md" ;;
  esac
}

# Save a git object (e.g. ":path", "HEAD:path") to $2, or remove $2 if absent.
blob() { git -C "$root" show "$1" > "$2" 2>/dev/null || rm -f "$2"; }

# True if both files are missing, or both exist with equal content.
same() {
  if [ -e "$1" ] || [ -e "$2" ]; then cmp -s "$1" "$2"; fi
}

# True if a generated file has an edit that regenerating or removing it would
# throw away: an unstaged edit (working tree differs from both the index and
# the new output) or a staged one (index differs from both HEAD and the new
# output). A missing new output means the file is stale and will be removed.
hand_edited() {
  blob ":$1" "$scratch/index"
  blob "HEAD:$1" "$scratch/head"
  if [ -e "$root/$1" ] && ! same "$root/$1" "$out/$1" && ! same "$root/$1" "$scratch/index"; then
    return 0
  fi
  [ -e "$scratch/index" ] && ! same "$scratch/index" "$out/$1" && ! same "$scratch/index" "$scratch/head"
}

# True if a file carries the generated-file marker (working tree copy, or the
# index copy when the working tree copy is gone).
has_marker() {
  if [ -e "$root/$1" ]; then
    grep -q "^<!-- Generated from .* by $script" "$root/$1"
  else
    git -C "$root" show ":$1" 2>/dev/null | grep -q "^<!-- Generated from .* by $script"
  fi
}

generated=$(cd "$out" && find . -type f | sed 's|^\./||' | sort)

# Generated agents whose source is gone. Hand-written agents (without the
# marker) are left alone. With --staged, agents only in the index count too.
stale=$(
  {
    for f in "$root"/.agents/agents/*.md "$root"/.github/agents/*.agent.md; do
      if [ -e "$f" ]; then echo "${f#"$root"/}"; fi
    done
    if [ "$mode" = --staged ]; then
      git -C "$root" ls-files -- '.agents/agents/*.md' '.github/agents/*.agent.md'
    fi
  } | sort -u | while read -r f; do
    if [ ! -e "$out/$f" ] && has_marker "$f"; then echo "$f"; fi
  done
)

if [ "$mode" != --check ]; then
  edited=0
  for f in $generated $stale; do
    if hand_edited "$f"; then
      src=$(source_of "$f")
      if [ -e "$out/$f" ]; then
        echo "$f is generated from $src and was edited by hand." >&2
        echo "  Move the change to $src, then undo it here: git checkout HEAD -- $f" >&2
      else
        echo "$f was generated from $src, which was removed, and has hand edits." >&2
        echo "  Restore $src, or discard the edits: git checkout HEAD -- $f" >&2
      fi
      edited=1
    fi
  done
  [ $edited = 0 ] || exit 1
fi

status=0

# Write or check each generated file. With --staged, also stage any file whose
# index copy differs from the new output (even if the working tree is current).
for f in $generated; do
  if [ "$mode" = --check ]; then
    if ! cmp -s "$out/$f" "$root/$f"; then
      echo "$f is out of date. Run $script" >&2
      status=1
    fi
    continue
  fi
  if ! cmp -s "$out/$f" "$root/$f"; then
    mkdir -p "$(dirname "$root/$f")"
    cp "$out/$f" "$root/$f"
    echo "Updated $f"
    # Conversion warnings are only worth showing when the file is rewritten.
    cat "$warn/$(echo "$f" | tr / _)" >&2
  fi
  if [ "$mode" = --staged ]; then
    blob ":$f" "$scratch/index"
    if ! cmp -s "$out/$f" "$scratch/index"; then git -C "$root" add -- "$f"; fi
  fi
done

# Remove stale generated agents.
for f in $stale; do
  if [ "$mode" = --check ]; then
    echo "$f is stale (its source was removed). Run $script" >&2
    status=1
    continue
  fi
  rm -f "$root/$f"
  echo "Removed $f"
  if [ "$mode" = --staged ]; then git -C "$root" rm -q --cached --ignore-unmatch -- "$f"; fi
done

exit $status
