#
# File:    brew-upgrade-safe_test.sh
# Created: 2026-12-28
# License: MIT
#
# Copyright (c) 2026 Michael Portner
#
# Tests the plan that bin/brew-upgrade-safe.sh builds. `brew` and `gh` are
# stubs that answer from the fixtures below and log every `brew upgrade`, so
# nothing is ever upgraded and no test needs a network. Sourced by run.sh.

SCRIPT="$REPO_DIR/bin/brew-upgrade-safe.sh"
work="$(new_scratch)"
mkdir -p "$work/bin" "$work/home"

cat > "$work/bin/brew" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  update) ;;
  outdated)
    case "$*" in
      *--formula*) cat "$STUB_DIR/formulae.json" ;;
      *) cat "$STUB_DIR/casks.json" ;;
    esac ;;
  info)
    for name in "$@"; do :; done
    case "$*" in
      *--cask*) printf '{"casks":[{"tap":"homebrew/cask","ruby_source_path":"Casks/%s.rb","artifacts":[]}]}\n' "$name" ;;
      *) printf '{"formulae":[{"tap":"%s","ruby_source_path":"Formula/%s.rb"}]}\n' "${name%/*}" "${name##*/}" ;;
    esac ;;
  upgrade) shift; printf '%s\n' "$*" >> "$STUB_DIR/upgrades" ;;
esac
STUB

# Answers with one commit, as old as $STUB_DIR/ages says for the .rb file.
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == api ]] || exit 0
file="${2##*/}"; file="${file%%.rb*}"
hours="$(awk -v n="$file" '$1 == n { print $2 }' "$STUB_DIR/ages")"
[[ -n "$hours" ]] || { echo '[]'; exit 0; }
then=$(( $(date -u +%s) - hours * 3600 ))
iso="$(date -u -r "$then" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$then" +%Y-%m-%dT%H:%M:%SZ)"
printf '[{"commit":{"message":"%s 2.0","committer":{"date":"%s"}}}]\n' "$file" "$iso"
STUB
chmod +x "$work/bin/brew" "$work/bin/gh"

cat > "$work/formulae.json" <<'JSON'
{"formulae":[
  {"name":"jq","installed_versions":["1.0"],"current_version":"2.0","pinned":false},
  {"name":"someone/tap/newtool","installed_versions":["1.0"],"current_version":"2.0","pinned":false},
  {"name":"someone/tap/oldtool","installed_versions":["1.0"],"current_version":"2.0","pinned":false}
]}
JSON
cat > "$work/casks.json" <<'JSON'
{"casks":[
  {"name":"fresh","installed_versions":["1.0"],"current_version":"2.0"},
  {"name":"soaked","installed_versions":["1.0"],"current_version":"2.0"},
  {"name":"undated","installed_versions":["1.0"],"current_version":"2.0"},
  {"name":"google-chrome","installed_versions":["1.0"],"current_version":"2.0"}
]}
JSON
# Hours since the release. 71 and 73 sit on both sides of 3 days.
cat > "$work/ages" <<'AGES'
newtool 71
oldtool 73
fresh 71
soaked 73
AGES

# run ARGS...: run the script with the stubs. Sets out (stdout and stderr) and
# status, and starts with an empty upgrade log.
run() {
  : > "$work/upgrades"
  status=0
  out="$(env -u COOLDOWN_DAYS STUB_DIR="$work" HOME="$work/home" \
    PATH="$work/bin:$PATH" bash "$SCRIPT" "$@" 2>&1 < /dev/null)" || status=$?
}

# section TITLE: the plan lines under one heading of $out.
section() {
  printf '%s\n' "$out" | awk -v t="$1" '
    index($0, "  " t) == 1 { on = 1; next }
    /^$/ { on = 0 }
    on'
}

# --- The default plan: 3 days, and other taps wait too ---
run --dry-run
assert_equals 0 "$status" "a dry run exits 0"
free="$(section 'No cooldown')"
ready="$(section 'Past cooldown')"
held="$(section 'Holding back')"
assert_contains "$out" 'Past cooldown, >= 3 days' "the default cooldown is 3 days"
assert_contains "$free" ' jq ' "a Homebrew formula does not wait"
assert_contains "$free" 'google-chrome' "a NEVER_GATE cask does not wait"
assert_not_contains "$free" 'someone/tap' "a formula from another tap is not free"
assert_contains "$held" 'someone/tap/newtool' "a new formula from another tap waits"
assert_contains "$ready" 'someone/tap/oldtool' "an old formula from another tap is ready"
assert_contains "$held" ' fresh ' "a cask younger than 3 days waits"
assert_contains "$ready" ' soaked ' "a cask older than 3 days is ready"
assert_contains "$held" 'release date unknown' "a cask with no date waits"
assert_equals '' "$(cat "$work/upgrades")" "a dry run upgrades nothing"

# --- --now skips the wait for the named packages only ---
run --dry-run --now fresh --now newtool
free="$(section 'No cooldown')"
assert_contains "$free" ' fresh ' "--now frees a cask"
assert_contains "$free" 'someone/tap/newtool' "--now matches the last part of a tap formula"
assert_contains "$free" 'cooldown skipped with --now' "the plan says why"
assert_contains "$(section 'Holding back')" 'undated' "--now leaves the other packages on hold"
assert_not_contains "$out" 'Note: --now' "no note when every name matches"

run --dry-run --now someone/tap/newtool
assert_contains "$(section 'No cooldown')" 'someone/tap/newtool' "--now matches a full name"

run --dry-run --now typo
assert_contains "$out" 'Note: --now typo' "a name that matches nothing is reported"
assert_contains "$(section 'Holding back')" ' fresh ' "a wrong name frees nothing"

# --- Bad arguments stop before anything runs ---
run --now
assert_equals 2 "$status" "--now needs a name"
run --now --dry-run
assert_equals 2 "$status" "--now does not take an option as the name"
assert_equals '' "$(cat "$work/upgrades")" "a bad argument upgrades nothing"

# --- The cooldown option still works, and held packages stay behind ---
run --dry-run -d 5
assert_contains "$(section 'Holding back')" ' soaked ' "-d 5 holds a 3-day-old cask"

run --yes --now fresh
assert_equals 0 "$status" "an upgrade run exits 0"
log="$(cat "$work/upgrades")"
assert_contains "$log" '--cask fresh google-chrome' "the --now cask is upgraded"
assert_contains "$log" 'someone/tap/oldtool' "a ready tap formula is upgraded"
assert_not_contains "$log" 'newtool' "a held formula is not upgraded"
assert_not_contains "$log" 'undated' "a held cask is not upgraded"

run
assert_equals 1 "$status" "without a terminal and --yes it refuses"
assert_equals '' "$(cat "$work/upgrades")" "a refusal upgrades nothing"
