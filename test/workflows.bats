#!/usr/bin/env bats
# Repo rules for CI configuration. These tests read the real repo's .github/
# files read-only. The checks are functions taking file paths so they can be
# exercised against scratch copies.

load test_helper

setup() {
  WF_DIR="$REAL_ROOT/.github/workflows"
  CHECKS="$WF_DIR/checks.yml"
  DEPENDABOT="$REAL_ROOT/.github/dependabot.yml"
  shopt -s nullglob
  FILES=("$WF_DIR"/*.yml "$WF_DIR"/*.yaml)
}

# Print file:line for every uses: not pinned to a 40-hex SHA with a # v comment.
unpinned_uses() {
  awk '
    /^[[:space:]]*-?[[:space:]]*uses:[[:space:]]/ {
      line=$0
      sub(/^[[:space:]]*-?[[:space:]]*uses:[[:space:]]*/, "", line)
      if (line ~ /^\.\//) next
      if (line !~ /^[A-Za-z0-9._-]+\/[A-Za-z0-9._\/-]+@[0-9a-f]{40}[[:space:]]+#[[:space:]]*v[0-9]/)
        printf "%s:%d: %s\n", FILENAME, FNR, $0
    }' "$@"
}

# Print file:line for every actions/checkout step lacking persist-credentials: false.
checkout_without_no_persist() {
  awk '
    function flush() {
      if (in_checkout && !found) printf "%s:%d: checkout step without persist-credentials: false\n", pf, start
      in_checkout = 0; found = 0
    }
    FNR == 1 { flush(); pf = FILENAME }
    /^[[:space:]]*-[[:space:]]/ { flush(); start = FNR }
    /uses:[[:space:]]*actions\/checkout@/ { in_checkout = 1 }
    /^[[:space:]]+persist-credentials:[[:space:]]*false[[:space:]]*(#.*)?$/ { found = 1 }
    END { flush() }
  ' "$@"
}

# Print the name of each file whose top-level permissions block lacks
# "contents: read" or grants any scope as write (or write-all). Job-level
# permissions are out of scope.
bad_permissions() {
  local f
  for f in "$@"; do
    awk '
      /^permissions:[[:space:]]*write-all/ { bad = 1 }
      /^permissions:[[:space:]]*(#.*)?$/ { inblock = 1; next }
      inblock && /^[^[:space:]#]/ { inblock = 0 }
      inblock && /^[[:space:]]+contents:[[:space:]]*read[[:space:]]*(#.*)?$/ { ok = 1 }
      inblock && /^[[:space:]]+[A-Za-z-]+:[[:space:]]*write([[:space:]]|$)/ { bad = 1 }
      END { exit (ok && !bad) ? 0 : 1 }
    ' "$f" || echo "$f"
  done
}

@test "given every workflow, when listing uses lines, then each is pinned to a 40-hex SHA with a version comment" {
  [ "${#FILES[@]}" -gt 0 ]
  bad=$(unpinned_uses "${FILES[@]}")
  if [ -n "$bad" ]; then
    printf 'unpinned or uncommented uses:\n%s\n' "$bad" >&2
    return 1
  fi
}

@test "given every workflow, when reading checkout steps, then each sets persist-credentials: false" {
  [ "${#FILES[@]}" -gt 0 ]
  bad=$(checkout_without_no_persist "${FILES[@]}")
  if [ -n "$bad" ]; then
    printf '%s\n' "$bad" >&2
    return 1
  fi
}

@test "given every workflow, when checking permissions, then top-level permissions are read-only" {
  [ "${#FILES[@]}" -gt 0 ]
  bad=$(bad_permissions "${FILES[@]}")
  if [ -n "$bad" ]; then
    printf 'top-level permissions must include contents: read and no write scope:\n%s\n' "$bad" >&2
    return 1
  fi
}

@test "given the repo, when looking for checks.yml, then it exists" {
  [ -f "$CHECKS" ]
}

@test "given checks.yml, when reading it, then it runs scripts/check.sh as a step" {
  [ -f "$CHECKS" ]
  grep -Eq '^[[:space:]]+run:[[:space:]]*(\./)?scripts/check\.sh[[:space:]]*$' "$CHECKS"
}

@test "given checks.yml, when reading it, then shellcheck and bats are no longer separate steps" {
  [ -f "$CHECKS" ]
  grep -Eq '^[[:space:]]+run:[[:space:]]*(\./)?scripts/check\.sh[[:space:]]*$' "$CHECKS"
  run ! grep -Eq '^[[:space:]]+run:[[:space:]]*shellcheck' "$CHECKS"
  run ! grep -Eq '^[[:space:]]+run:[[:space:]]*bats([[:space:]]|$)' "$CHECKS"
}

@test "given checks.yml, when reading it, then it installs an exact bats version before running scripts/check.sh" {
  [ -f "$CHECKS" ]
  grep -Eq 'bats@[0-9]+\.[0-9]+\.[0-9]+' "$CHECKS"
  install=$(grep -nE 'bats@[0-9]+\.[0-9]+\.[0-9]+' "$CHECKS" | head -1 | cut -d: -f1)
  check=$(grep -nE '^[[:space:]]+run:[[:space:]]*(\./)?scripts/check\.sh[[:space:]]*$' "$CHECKS" | head -1 | cut -d: -f1)
  [ -n "$install" ]
  [ -n "$check" ]
  [ "$install" -lt "$check" ]
}

@test "given checks.yml, when reading it, then it runs an exact zizmor version on the workflows" {
  [ -f "$CHECKS" ]
  grep -Eq 'zizmor==[0-9]+\.[0-9]+\.[0-9]+[^#]*\.github/workflows' "$CHECKS"
}

@test "given checks.yml, when reading the zizmor step, then it sets GH_TOKEN" {
  [ -f "$CHECKS" ]
  awk '
    /^[[:space:]]*-[[:space:]]/ { if (z && t) found = 1; z = 0; t = 0 }
    /zizmor==/ { z = 1 }
    /^[[:space:]]+GH_TOKEN:[[:space:]]*[^[:space:]]/ { t = 1 }
    END { if (z && t) found = 1; exit found ? 0 : 1 }
  ' "$CHECKS"
}

@test "given the repo, when looking for dependabot.yml, then it exists" {
  [ -f "$DEPENDABOT" ]
}

@test "given dependabot.yml, when reading it, then it is version 2" {
  [ -f "$DEPENDABOT" ]
  grep -Eq '^version:[[:space:]]*2[[:space:]]*$' "$DEPENDABOT"
}

@test "given dependabot.yml, when reading it, then it updates github-actions from the root directory weekly" {
  [ -f "$DEPENDABOT" ]
  grep -Eq 'package-ecosystem:[[:space:]]*"?github-actions"?[[:space:]]*$' "$DEPENDABOT"
  grep -Eq 'directory:[[:space:]]*"/"' "$DEPENDABOT"
  grep -Eq 'interval:[[:space:]]*"?weekly"?[[:space:]]*$' "$DEPENDABOT"
}

@test "given dependabot.yml, when Dependabot builds a commit subject, then it passes the Conventional Commits check" {
  [ -f "$DEPENDABOT" ]
  prefix=$(sed -n 's/^[[:space:]]*prefix:[[:space:]]*"\{0,1\}\([^"[:space:]]*\)"\{0,1\}[[:space:]]*$/\1/p' "$DEPENDABOT")
  [ -n "$prefix" ]
  scope=
  grep -Eq '^[[:space:]]*include:[[:space:]]*"?scope"?[[:space:]]*$' "$DEPENDABOT" && scope='(deps)'
  printf '%s%s: bump actions/checkout from 6 to 7\n' "$prefix" "$scope" > "$BATS_TEST_TMPDIR/msg"
  run "$REAL_ROOT/scripts/check-commit-messages.sh" --file "$BATS_TEST_TMPDIR/msg"
  [ "$status" -eq 0 ]
}

@test "given commits.yml, when reading it, then it runs check-commit-messages.sh on the PR range" {
  [ -f "$WF_DIR/commits.yml" ]
  grep -Eq 'scripts/check-commit-messages\.sh[[:space:]]+"\$BASE\.\.\$HEAD"' "$WF_DIR/commits.yml"
}
