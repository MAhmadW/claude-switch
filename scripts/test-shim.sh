#!/usr/bin/env bash
# Tests for the `claude` shim and the `claude-switch` CLI.
#
# A fake `claude` stands in for the real binary. It prints the
# CLAUDE_CONFIG_DIR, the CLAUDE_SWITCH_PROFILE and the arguments it received,
# so each test can see what the scripts decided. Everything runs in a temp
# directory: nothing under your real HOME is read or written.
set -u

repo=$(cd "$(dirname "$0")/.." && pwd)
src=$repo/ClaudeSwitch/Resources/shim

T=$(mktemp -d "${TMPDIR:-/tmp}/claude-switch-test.XXXXXX")
trap 'rm -rf "$T"' EXIT

# Sandbox layout, mirroring a real install:
#   $T/root/bin/claude                 the shim under test
#   $T/root/profiles/{work,personal}   two profile directories
#   $T/root/active                     names the active profile
#   $T/realbin/claude                  the fake real binary
#   $T/home                            throwaway HOME
root=$T/root
mkdir -p "$root/bin" "$root/profiles/work" "$root/profiles/personal" "$T/realbin" "$T/home/.local/bin"

cat > "$T/realbin/claude" <<'EOF'
#!/bin/sh
# NEST_SWITCH_TO=<name> imitates a running session in which the active profile
# is switched and then something runs `claude` again.
if [ -n "${NEST_SWITCH_TO:-}" ]; then
  echo "$NEST_SWITCH_TO" > "$CLAUDE_SWITCH_HOME/active"
  unset NEST_SWITCH_TO
  exec claude "$@"
fi
printf 'CFG=%s\n' "${CLAUDE_CONFIG_DIR-<unset>}"
printf 'PROFILE=%s\n' "${CLAUDE_SWITCH_PROFILE-<unset>}"
printf 'ARGS=%s\n' "$*"
exit "${FAKE_EXIT:-0}"
EOF
chmod +x "$T/realbin/claude"
cp "$src/claude" "$src/claude-switch" "$root/bin/"
chmod +x "$root/bin/claude" "$root/bin/claude-switch"

# The work profile looks logged in; personal and default do not.
printf '{\n  "oauthAccount": {\n    "emailAddress": "work@example.com"\n  }\n}\n' > "$root/profiles/work/.claude.json"

export CLAUDE_SWITCH_HOME=$root
export HOME=$T/home
active=$root/active
shim_dir=$root/bin
real_dir=$T/realbin
sys=/usr/bin:/bin
default_path=$shim_dir:$real_dir:$sys
TEST_PATH=$default_path

pass=0
fail=0

check() { # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
    printf 'ok   %s\n' "$1"
  else
    fail=$((fail + 1))
    printf 'FAIL %s\n     expected: %s\n     actual:   %s\n' "$1" "$2" "$3"
  fi
}

contains() { # contains <name> <text> <substring>
  case $2 in
    *"$3"*) check "$1" ok ok ;;
    *)      check "$1" "text containing '$3'" "$2" ;;
  esac
}

# run [VAR=value ...] claude [args]
# Runs through TEST_PATH with the shim's input variables cleared first.
run()    { env -u CLAUDE_SWITCH_PROFILE -u CLAUDE_CONFIG_DIR -u CLAUDE_SWITCH_DEBUG PATH="$TEST_PATH" "$@"; }
cfg()    { run "$@" 2>/dev/null | sed -n 1p; }   # the fake's CFG= line
pin()    { run "$@" 2>/dev/null | sed -n 2p; }   # the fake's PROFILE= line
args()   { run "$@" 2>/dev/null | sed -n 3p; }   # the fake's ARGS= line
errors() { run "$@" 2>&1 >/dev/null; }           # stderr only

echo "# which profile"
rm -f "$active"
check "no active file -> default login"              "CFG=<unset>"                 "$(cfg claude)"
echo work > "$active"
check "active file names work -> work"               "CFG=$root/profiles/work"     "$(cfg claude)"
check "CLAUDE_SWITCH_PROFILE overrides the file"     "CFG=$root/profiles/personal" "$(cfg CLAUDE_SWITCH_PROFILE=personal claude)"
check "CLAUDE_SWITCH_PROFILE=default forces default" "CFG=<unset>"                 "$(cfg CLAUDE_SWITCH_PROFILE=default claude)"
check "caller's CLAUDE_CONFIG_DIR is untouched"      "CFG=/custom/dir"             "$(cfg CLAUDE_CONFIG_DIR=/custom/dir claude)"
printf '  work \n\n' > "$active"
check "whitespace in the active file is ignored"     "CFG=$root/profiles/work"     "$(cfg claude)"

echo "# bad input falls back to default, with a warning"
echo missing > "$active"
check    "profile without a directory -> default" "CFG=<unset>"      "$(cfg claude)"
contains "profile without a directory warns"      "$(errors claude)" "has no directory"
echo ../evil > "$active"
check    "invalid name -> default"                "CFG=<unset>"      "$(cfg claude)"
contains "invalid name warns"                     "$(errors claude)" "invalid profile name"

echo "# a session keeps its account"
echo work > "$active"
check "a session exports the profile it chose" "PROFILE=work"    "$(pin claude)"
echo default > "$active"
check "a default session exports default"      "PROFILE=default" "$(pin claude)"
check "claude inside a default session ignores a later switch" \
  "CFG=<unset>" "$(cfg NEST_SWITCH_TO=work claude)"
echo work > "$active"
check "claude inside a named session ignores a later switch" \
  "CFG=$root/profiles/work" "$(cfg NEST_SWITCH_TO=default claude)"
check "a caller-set config dir drops a pin that no longer matches" \
  "PROFILE=<unset>" "$(pin CLAUDE_CONFIG_DIR=/custom/dir CLAUDE_SWITCH_PROFILE=work claude)"

echo "# handing over to the real binary"
echo work > "$active"
check "arguments pass through" "ARGS=auth status --json" "$(args claude auth status --json)"
run FAKE_EXIT=7 claude >/dev/null 2>&1
check "exit code passes through" 7 "$?"
contains "debug mode reports the decision" "$(errors CLAUDE_SWITCH_DEBUG=1 claude)" "profile=work source=active-file"

echo "# finding the real binary"
mkdir "$T/copy"
cp "$shim_dir/claude" "$T/copy/claude"
TEST_PATH=$T/copy:$shim_dir:$real_dir:$sys
check "copies of the shim on PATH are skipped" "CFG=$root/profiles/work" "$(cfg claude)"
TEST_PATH=$shim_dir:$sys   # no real binary on PATH from here on
cp "$real_dir/claude" "$HOME/.local/bin/claude"
check "falls back to ~/.local/bin/claude" "CFG=$root/profiles/work" "$(cfg claude)"
rm "$HOME/.local/bin/claude"
run claude >/dev/null 2>&1
check "exits 127 when there is no real binary" 127 "$?"
TEST_PATH=$default_path

exists() { if [ -d "$1" ]; then echo yes; else echo no; fi; }

echo "# cli: use and current"
run claude-switch use personal >/dev/null 2>&1
check "use writes the active file"                      personal    "$(cat "$active")"
check "current reads the active file"                   personal    "$(run claude-switch current)"
check "current follows CLAUDE_SWITCH_PROFILE"           work        "$(run CLAUDE_SWITCH_PROFILE=work claude-switch current)"
check "current maps a profile's config dir to its name" work        "$(run CLAUDE_CONFIG_DIR="$root/profiles/work" claude-switch current)"
check "current reports any other config dir as custom"  "custom:/x" "$(run CLAUDE_CONFIG_DIR=/x claude-switch current)"
check "current falls back to default for a missing profile" default "$(run CLAUDE_SWITCH_PROFILE=nope claude-switch current)"
run claude-switch use nope >/dev/null 2>&1
check "use rejects a profile that does not exist"       1           "$?"
check "a rejected use leaves the active file alone"     personal    "$(cat "$active")"
run claude-switch use ../x >/dev/null 2>&1
check "use rejects an invalid name"                     1           "$?"
contains "use says when this shell stays pinned" \
  "$(run CLAUDE_SWITCH_PROFILE=work claude-switch use default)" "this shell stays on work"
check "use default"                                     default     "$(cat "$active")"

echo "# cli: list"
list=$(run claude-switch list)
contains "list marks the active profile" "$list" "* default"
contains "list shows the account email"  "$list" "work@example.com"
contains "list shows profiles that are not logged in" \
  "$(printf '%s\n' "$list" | grep personal)" "(not logged in)"

echo "# cli: add, login, logout, remove"
out=$(run claude-switch add newprof 2>/dev/null)
check    "add creates the profile folder"          yes    "$(exists "$root/profiles/newprof")"
contains "add starts login in that folder"         "$out" "CFG=$root/profiles/newprof"
contains "add labels the session with the profile" "$out" "PROFILE=newprof"
contains "add runs claude auth login"              "$out" "ARGS=auth login"
run claude-switch add newprof >/dev/null 2>&1
check "add rejects an existing profile"            1      "$?"
run claude-switch add default >/dev/null 2>&1
check "add rejects the name default"               1      "$?"
run claude-switch logout default >/dev/null 2>&1
check "logout refuses the default account"         1      "$?"
contains "logout runs in the profile's folder" \
  "$(run claude-switch logout work 2>/dev/null)" "CFG=$root/profiles/work"
echo n | run claude-switch remove newprof >/dev/null 2>&1
check "remove keeps the folder unless confirmed"   yes    "$(exists "$root/profiles/newprof")"
run claude-switch use newprof >/dev/null 2>&1
echo "a session" > "$root/profiles/newprof/session.jsonl"
out=$(echo y | run claude-switch remove newprof 2>&1)
trashed=$(ls -d "$HOME"/.Trash/claude-switch-newprof-* 2>/dev/null)
contains "remove logs the profile out first"       "$out" "ARGS=auth logout"
check    "remove takes the folder out of profiles" no     "$(exists "$root/profiles/newprof")"
check    "remove moves the folder to the Trash"    yes    "$(exists "$trashed")"
check    "the folder's files survive in the Trash" "a session" "$(cat "$trashed/session.jsonl" 2>/dev/null)"
contains "remove says where the folder went"       "$out" "Trash as claude-switch-newprof-"
check    "removing the active profile makes default active" default "$(cat "$active")"

# A Trash that cannot be used: nothing may be lost. Here it is a plain file.
mkdir -p "$root/profiles/stuck" "$T/notrash"
: > "$T/notrash/.Trash"
run claude-switch use stuck >/dev/null 2>&1
echo y | run HOME="$T/notrash" claude-switch remove stuck >/dev/null 2>&1
check "remove fails when the Trash cannot be used"       1     "$?"
check "the folder is kept when the Trash cannot be used" yes   "$(exists "$root/profiles/stuck")"
check "the active profile is kept as well"               stuck "$(cat "$active")"
run claude-switch use default >/dev/null 2>&1

echo "# cli: doctor and usage"
contains "doctor sees the shim first on PATH" "$(run claude-switch doctor 2>&1)" "claude resolves to the shim"
run claude-switch bogus >/dev/null 2>&1
check "an unknown command exits 2" 2 "$?"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
