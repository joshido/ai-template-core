#!/bin/sh
# Generate tool-specific copies of the Claude Code subagents:
#   .claude/agents/*.md -> .agents/agents/*.md (Antigravity CLI), .github/agents/*.agent.md (Copilot),
#                          .codex/agents/*.toml (Codex)
#   .agents/skills/<name>/SKILL.md -> .claude/skills/<name>/SKILL.md (Claude Code)
#   .claude/rules/*.md -> .agents/rules/*.md (Antigravity CLI)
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

# Plugins that work only in Claude Code and Copilot CLI. They are dropped from the
# "Plugins: a, b." sentences in the Antigravity and Codex agents.
claude_only_plugins="|Code Review|PR Review Toolkit|Code Simplifier|Commit Commands|"

# awk functions: remove the Claude-only plugins (the drop variable) from a
# "Plugins: a, b." sentence. Drops the whole sentence, and its leading space, if
# none are left. Lines that need no change are returned as they are.
plugin_filter='
  function filter(line,   pre, post, items, n, i, kept, dropped) {
    if (!match(line, /Plugins: [^.]*\./)) return line
    pre = substr(line, 1, RSTART - 1); post = substr(line, RSTART + RLENGTH)
    n = split(substr(line, RSTART + 9, RLENGTH - 10), items, /, /)
    for (i = 1; i <= n; i++) {
      if (index(drop, "|" items[i] "|")) dropped = 1
      else kept = kept (kept == "" ? "" : ", ") items[i]
    }
    if (!dropped) return line
    if (kept == "") { sub(/ $/, "", pre); return pre post }
    return pre "Plugins: " kept "." post
  }
  # A removed line also takes the blank line after it when the line before it was
  # blank (or there is none), so no double blank is left and no paragraphs merge.
  function emit(line,   l) {
    l = filter(line)
    if (l ~ /^[ \t]*$/ && line !~ /^[ \t]*$/) { skipblank = !emitted || lastblank; return }
    if (line == "" && skipblank) { skipblank = 0; return }
    skipblank = 0; emitted = 1; lastblank = (l ~ /^[ \t]*$/); print l
  }
'

# Print a source file from the index (--staged) or the working tree.
src() {
  if [ "$mode" = --staged ]; then git -C "$root" show ":$1"; else cat "$root/$1"; fi | sed "s/$(printf '\r')\$//"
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

# List skill sources (.agents/skills/<name>/SKILL.md), relative to the repo root.
skill_sources() {
  if [ "$mode" = --staged ]; then
    git -C "$root" ls-files -- '.agents/skills'
  else
    for f in "$root"/.agents/skills/*/SKILL.md; do
      [ -e "$f" ] && echo "${f#"$root"/}"
    done
  fi | grep -E '^\.agents/skills/[^/]+/SKILL\.md$' || true
}

# List the other files in skill folders. Only SKILL.md is copied.
skill_extras() {
  if [ "$mode" = --staged ]; then
    git -C "$root" ls-files -- '.agents/skills'
  else
    (cd "$root" && find .agents/skills -type f 2>/dev/null | sort)
  fi | grep -Ev '^\.agents/skills/[^/]+/SKILL\.md$' || true
}

# List rule sources (.claude/rules/*.md), relative to the repo root.
rule_sources() {
  if [ "$mode" = --staged ]; then
    git -C "$root" ls-files -- '.claude/rules'
  else
    for f in "$root"/.claude/rules/*.md; do
      [ -e "$f" ] && echo ".claude/rules/${f##*/}"
    done
  fi | grep -E '^\.claude/rules/[^/]+\.md$' || true
}

# List rule files in subfolders of .claude/rules, which Antigravity cannot mirror.
nested_rules() {
  if [ "$mode" = --staged ]; then
    git -C "$root" ls-files -- '.claude/rules'
  else
    (cd "$root" && find .claude/rules -mindepth 2 -type f -name '*.md' 2>/dev/null | sort)
  fi | grep -E '^\.claude/rules/.+/.+\.md$' || true
}

# Convert a Claude Code subagent (stdin) to another tool's format.
# Keeps name, description and tools (mapped to the target's tool names).
# The model comes from antigravity-model: or copilot-model: in the source; Claude's
# own model: is dropped. Without one, the target uses its default model.
convert_agent() { # $1 = antigravity | copilot, $2 = source path
  awk -v fmt="$1" -v source="$2" -v script="$script" -v drop="$claude_only_plugins" "$plugin_filter"'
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
      # disallowedTools: also knows tools that tools: has no target for (unknown names are ignored).
      for (k in map) dmap[tolower(k)] = map[k]
      dmap["notebookedit"] = (fmt == "antigravity" ? "edit_file" : "edit")
      if (fmt == "copilot") { dmap["task"] = "agent"; dmap["todowrite"] = "todo" }
    }
    fm < 2 && /^---[ \t]*$/ {
      if (++fm == 2) {
        print "---"
        for (i = 1; i <= n; i++) print keep[i]
        if (model != "") print "model: " model
        if (!hastools && fmt == "antigravity") tools = "Bash, Read, Write, Edit, WebSearch"
        count = split(disallowed, dl, ",")
        for (i = 1; i <= count; i++) { t = trim(dl[i]); if (tolower(t) in dmap) gone[dmap[tolower(t)]] = 1 }
        if (fmt == "copilot" && !hastools && hasdis) {
          # Without tools: Copilot gets every tool; list them so the disallowed ones can be left out.
          count = split("execute read edit search agent web todo github/*", list, " ")
          line = ""
          for (i = 1; i <= count; i++) if (!gone[list[i]]) line = line (line == "" ? "" : ", ") "\"" list[i] "\""
          print "tools: [" line "]"
        } else if (tools != "") {
          count = split(tools, list, ",")
          line = ""
          for (i = 1; i <= count; i++) {
            t = trim(list[i])
            if (!(t in map)) { printf "%s: no %s equivalent for tool %s, skipped\n", source, fmt, t > "/dev/stderr"; continue }
            if (gone[map[t]] || seen[map[t]]++) continue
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
      else if ($0 ~ /^disallowedTools:/) { disallowed = substr($0, 17); hasdis = 1 }
      else if ($0 ~ "^" fmt "-model:") { model = $0; sub(/^[a-z]+-model:[ \t]*/, "", model) }
      next
    }
    { if (fmt == "antigravity") emit($0); else print }
  '
}

# Convert a Claude Code subagent (stdin) to a Codex custom agent (TOML).
# Keeps name, description and the body; codex-model:, codex-sandbox: and
# codex-reasoning-effort: become model, sandbox_mode and model_reasoning_effort. Claude's own model: is dropped.
convert_codex() { # $1 = source path
  awk -v source="$1" -v script="$script" -v drop="$claude_only_plugins" "$plugin_filter"'
    function trim(s) { gsub(/^[ \t"]+|[ \t"]+$/, "", s); return s }
    function value(s) { sub(/^[a-z-]+:/, "", s); return trim(s) }
    function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
    fm < 2 && /^---[ \t]*$/ {
      if (++fm == 2) {
        print "# Generated from " source " by " script ". Edit that file instead."
        print "name = \"" esc(name) "\""
        print "description = \"" esc(desc) "\""
        if (model != "") print "model = \"" esc(model) "\""
        if (sandbox != "") print "sandbox_mode = \"" esc(sandbox) "\""
        if (effort != "") print "model_reasoning_effort = \"" esc(effort) "\""
        print "developer_instructions = \047\047\047"
      }
      next
    }
    fm == 1 {
      if ($0 ~ /^name:/) name = value($0)
      else if ($0 ~ /^description:/) desc = value($0)
      else if ($0 ~ /^codex-model:/) model = value($0)
      else if ($0 ~ /^codex-sandbox:/) sandbox = value($0)
      else if ($0 ~ /^codex-reasoning-effort:/) effort = value($0)
      next
    }
    fm == 2 && !started && $0 ~ /^[ \t]*$/ { next }
    fm == 2 { started = 1; emit($0) }
    END { print "\047\047\047" }
  '
}

# Convert a shared skill (stdin) to its Claude Code copy: the frontmatter as it is,
# then the marker, then the body without its leading blank lines.
convert_skill() { # $1 = source path
  awk -v source="$1" -v script="$script" '
    skfm < 2 && /^---[ \t]*$/ {
      skfm++; print
      if (skfm == 2) {
        print ""
        print "<!-- Generated from " source " by " script ". Edit that file instead. -->"
        print ""
      }
      next
    }
    skfm == 1 { print; next }
    !skbody && /^[ \t]*$/ { next }
    { skbody = 1; print }
  '
}

# Convert a scoped rule (stdin) to an Antigravity rule. paths: become one quoted,
# comma-separated globs string (trigger: glob); without paths the rule is always_on.
# Exits 1 for a path Antigravity's globs string cannot hold (a comma or a double quote) and
# for forms it cannot mirror faithfully (inline or empty paths, comments or single quotes in
# the list, block-scalar descriptions, unclosed frontmatter).
convert_rule() { # $1 = source path
  awk -v source="$1" -v script="$script" '
    function trim(s) { gsub(/^[ \t"\047]+|[ \t"\047]+$/, "", s); return s }
    function unsupported(what) {
      print source ": unsupported " what " form; use a block list of plain or double-quoted globs" > "/dev/stderr"
      rlbad = 1
    }
    function hascomment(s,   j, c, inq) {
      for (j = 1; j <= length(s); j++) {
        c = substr(s, j, 1)
        if (c == "\"") inq = !inq
        else if (c == "#" && !inq) return 1
      }
      return 0
    }
    function header(   i, globs) {
      print "---"
      if (rlcount > 0) {
        for (i = 1; i <= rlcount; i++) globs = globs (i > 1 ? ", " : "") rlpath[i]
        print "trigger: glob"
        print "globs: \"" globs "\""
      } else print "trigger: always_on"
      if (rldesc != "") { gsub(/\\/, "\\\\", rldesc); gsub(/"/, "\\\"", rldesc); print "description: \"" rldesc "\"" }
      print "---"
      print ""
      print "<!-- Generated from " source " by " script ". Edit that file instead. -->"
      print ""
      rlfm = 2
    }
    NR == 1 && /^---[ \t]*$/ { rlfm = 1; next }
    rlfm == 1 && /^---[ \t]*$/ { if (rlseen && rlitems == 0) unsupported("paths:"); header(); next }
    rlfm == 1 {
      if ($0 ~ /^[ \t]*#/) next
      if ($0 ~ /^paths:/) {
        v = $0; sub(/^paths:/, "", v); gsub(/[ \t]+$/, "", v)
        if (v != "") { unsupported("paths:"); rlin = 0; next }
        rlin = 1; rlseen = 1; next
      }
      if ($0 ~ /^[ \t]*-/ && rlin) {
        v = $0; sub(/^[ \t]*-/, "", v); gsub(/^[ \t]+|[ \t]+$/, "", v)
        rlitems++
        if (v ~ /^\047/ || hascomment(v)) unsupported("paths:")
        else {
          v = trim(v)
          if (v ~ /[,"]/) { print source ": paths must not contain a comma or a double quote: " v > "/dev/stderr"; rlbad = 1 }
          else if (v == "") unsupported("paths: empty item")
          else rlpath[++rlcount] = v
        }
        next
      }
      if ($0 ~ /^[^ \t]/) rlin = 0
      if ($0 ~ /^description:/) {
        rldesc = $0; sub(/^description:/, "", rldesc); gsub(/^[ \t]+/, "", rldesc)
        if (rldesc ~ /^[>|]/) { print source ": unsupported description: block scalar; use a single-line value" > "/dev/stderr"; rlbad = 1; rldesc = "" }
        else {
          rldesc = trim(rldesc)
          if (rldesc == "") { print source ": unsupported description: empty value; use a single-line value" > "/dev/stderr"; rlbad = 1 }
        }
      }
      next
    }
    rlfm == 0 { header() }
    !rlbody && /^[ \t]*$/ { next }
    { rlbody = 1; print }
    END {
      if (rlfm == 1) { print source ": unclosed frontmatter: missing the closing ---" > "/dev/stderr"; exit 1 }
      if (rlfm < 2) header()
      exit rlbad
    }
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
  # Codex only accepts these sandbox modes, and its TOML string cannot hold '''.
  sandbox=$(src "$a" | awk '
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^codex-sandbox:/ { sub(/^codex-sandbox:/, ""); gsub(/^[ \t"]+|[ \t"]+$/, ""); print; exit }')
  case $sandbox in
    ""|read-only|workspace-write|danger-full-access) ;;
    *) echo "$a: codex-sandbox must be read-only, workspace-write or danger-full-access" >&2; invalid=1 ;;
  esac
  effort=$(src "$a" | awk '
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^codex-reasoning-effort:/ { sub(/^codex-reasoning-effort:/, ""); gsub(/^[ \t"]+|[ \t"]+$/, ""); print; exit }')
  case $effort in
    ""|low|medium|high|xhigh|max|ultra) ;;
    *) echo "$a: codex-reasoning-effort must be low, medium, high, xhigh, max or ultra" >&2; invalid=1 ;;
  esac
  if src "$a" | awk '/^---[ \t]*$/ && fm < 2 { fm++; next } fm == 2 && index($0, "\047\047\047") { found = 1 } END { exit !found }'; then
    echo "$a: body contains ''' which cannot be written to Codex TOML" >&2
    invalid=1
  fi
  # Every agent needs a name, a description without control characters, and a body.
  for problem in $(src "$a" | awk '
    NR == 1 && !/^---[ \t]*$/ { print "frontmatter"; exit }
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^name:/ { v = $0; sub(/^name:/, "", v); gsub(/^[ \t"]+|[ \t"]+$/, "", v); if (v != "") hasname = 1 }
    fm == 1 && /^description:/ {
      v = $0; sub(/^description:/, "", v); gsub(/^[ \t"]+|[ \t"]+$/, "", v)
      if (v != "") hasdesc = 1
      gsub(/\t/, "", v); if (v ~ /[[:cntrl:]]/) print "control"
    }
    END { if (fm < 2 || !hasname || !hasdesc) print "frontmatter" }' | sort -u); do
    case $problem in
      frontmatter) echo "$a: frontmatter must set name and description" >&2 ;;
      control) echo "$a: description contains control characters" >&2 ;;
    esac
    invalid=1
  done
  if ! src "$a" | awk '/^---[ \t]*$/ && fm < 2 { fm++; next } fm == 2 && $0 !~ /^[ \t]*$/ { found = 1 } END { exit !found }'; then
    echo "$a: body is empty" >&2
    invalid=1
  elif ! src "$a" | awk -v drop="$claude_only_plugins" "$plugin_filter"'
      /^---[ \t]*$/ && fm < 2 { fm++; next }
      fm == 2 && filter($0) !~ /^[ \t]*$/ { found = 1 }
      END { exit !found }'; then
    echo "$a: body is empty after removing Claude-only plugins" >&2
    invalid=1
  fi
  # A malformed disallowedTools would silently keep tools the agent should not have.
  bad=$(src "$a" | awk '
    /^---[ \t]*$/ { if (++fm == 2) exit; next }
    fm == 1 && /^disallowedTools:/ {
      v = $0; sub(/^disallowedTools:/, "", v)
      if (v ~ /^[ \t]*$/) print "bad"
      n = split(v, list, ",")
      for (i = 1; i <= n; i++) {
        e = list[i]; gsub(/^[ \t"]+|[ \t"]+$/, "", e)
        if (e == "" || e ~ /[^A-Za-z0-9_*():.\/-]/) print "bad"
      }
    }' | sort -u)
  if [ -n "$bad" ]; then
    echo "$a: disallowedTools must be a comma-separated list of tool names" >&2
    invalid=1
  fi
  # disallowedTools must leave at least one tool in each target (checked by converting).
  if src "$a" | grep -q '^disallowedTools:'; then
    for target in antigravity copilot; do
      left=$(src "$a" | convert_agent "$target" "$a" 2>/dev/null | awk '
        /^---[ \t]*$/ { if (++fm == 2) exit; next }
        /^tools:/ && $0 !~ /^tools: \[\]$/ { print "yes" }')
      if [ -z "$left" ]; then
        echo "$a: disallowedTools removes every tool for $target" >&2
        invalid=1
      fi
    done
  fi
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
# A skill needs frontmatter with a name matching its folder, and a description.
for a in $(skill_sources); do
  folder=${a#.agents/skills/}; folder=${folder%/SKILL.md}
  ok=$(src "$a" | awk -v folder="$folder" '
    NR == 1 && !/^---[ \t]*$/ { exit }
    /^---[ \t]*$/ { if (++skfm == 2) { print (skname == folder && skdesc ? "yes" : "no"); exit } next }
    skfm == 1 && /^name:/ { v = $0; sub(/^name:/, "", v); gsub(/^[ \t"\047]+|[ \t"\047]+$/, "", v); skname = v }
    skfm == 1 && /^description:/ { v = $0; sub(/^description:/, "", v); gsub(/^[ \t"\047]+|[ \t"\047]+$/, "", v); if (v != "") skdesc = 1 }')
  if [ "$ok" != yes ]; then
    echo "$a: skill frontmatter must set name (matching its folder) and description" >&2
    invalid=1
  fi
done
# Rules with a path or form that cannot be mirrored faithfully are rejected.
for a in $(rule_sources); do
  src "$a" | convert_rule "$a" > /dev/null || invalid=1
done
for a in $(nested_rules); do
  echo "$a: nested rule files are not supported; Antigravity only reads files directly in .agents/rules/" >&2
  invalid=1
done
[ $invalid = 0 ] || exit 1

# Build every generated file in $out.
mkdir -p "$out/.agents/agents" "$out/.github/agents" "$out/.codex/agents"
for a in $(agent_sources); do
  name=${a##*/}
  src "$a" | convert_agent antigravity "$a" > "$out/.agents/agents/$name" 2> "$warn/.agents_agents_$name"
  src "$a" | convert_agent copilot "$a" > "$out/.github/agents/${name%.md}.agent.md" 2> "$warn/.github_agents_${name%.md}.agent.md"
  src "$a" | convert_codex "$a" > "$out/.codex/agents/${name%.md}.toml" 2> "$warn/.codex_agents_${name%.md}.toml"
done

for a in $(skill_sources); do
  dest=.claude/skills/${a#.agents/skills/}
  mkdir -p "$out/$(dirname "$dest")"
  src "$a" | convert_skill "$a" > "$out/$dest" 2> "$warn/$(echo "$dest" | tr / _)"
done
for f in $(skill_extras); do
  echo "$f: only SKILL.md is copied to .claude/skills" >&2
done

for a in $(rule_sources); do
  dest=.agents/rules/${a##*/}
  mkdir -p "$out/.agents/rules"
  src "$a" | convert_rule "$a" > "$out/$dest" 2> "$warn/$(echo "$dest" | tr / _)"
done

# The source a generated file is built from.
source_of() {
  case $1 in
    .agents/agents/*) echo ".claude/agents/${1##*/}" ;;
    .github/agents/*) n=${1##*/}; echo ".claude/agents/${n%.agent.md}.md" ;;
    .codex/agents/*) n=${1##*/}; echo ".claude/agents/${n%.toml}.md" ;;
    .claude/skills/*) n=${1#.claude/skills/}; echo ".agents/skills/$n" ;;
    .agents/rules/*) echo ".claude/rules/${1##*/}" ;;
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
  if [ -e "$root/$1" ]; then cat "$root/$1"; else git -C "$root" show ":$1" 2>/dev/null || true; fi | case $1 in
    *.toml) head -n 1 | grep -q "^# Generated from .* by $script" ;;
    *) grep -q "^<!-- Generated from .* by $script" ;;
  esac
}

generated=$(cd "$out" && find . -type f | sed 's|^\./||' | sort)

# Generated agents whose source is gone. Hand-written agents (without the
# marker) are left alone. With --staged, agents only in the index count too.
stale=$(
  {
    for f in "$root"/.agents/agents/*.md "$root"/.github/agents/*.agent.md "$root"/.codex/agents/*.toml "$root"/.claude/skills/*/SKILL.md "$root"/.agents/rules/*.md; do
      if [ -e "$f" ]; then echo "${f#"$root"/}"; fi
    done
    if [ "$mode" = --staged ]; then
      git -C "$root" ls-files -- '.agents/agents/*.md' '.github/agents/*.agent.md' '.codex/agents/*.toml' '.claude/skills/*/SKILL.md' '.agents/rules/*.md'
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
  case $f in .claude/skills/*) rmdir "$(dirname "$root/$f")" 2>/dev/null || true ;; esac
  echo "Removed $f"
  if [ "$mode" = --staged ]; then git -C "$root" rm -q --cached --ignore-unmatch -- "$f"; fi
done

exit $status
