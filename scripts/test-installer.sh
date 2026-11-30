#!/usr/bin/env bash
# Tests the app's install, uninstall and purge commands.
#
# Everything runs against a throwaway home folder, through the built app's
# command-line flags. Your real home, ~/.zshrc and login items are not touched.
#
#   scripts/build.sh && bash scripts/test-installer.sh
#   APP=build/Release/ClaudeSwitch.app bash scripts/test-installer.sh
set -u

repo=$(cd "$(dirname "$0")/.." && pwd)
app=${APP:-$repo/build/Debug/ClaudeSwitch.app}
bin=$app/Contents/MacOS/ClaudeSwitch
if [ ! -x "$bin" ]; then
  echo "no app at $app; run scripts/build.sh first" >&2
  exit 2
fi

T=$(mktemp -d "${TMPDIR:-/tmp}/claude-switch-install.XXXXXX")
trap 'rm -rf "$T"' EXIT
home=$T/home
root=$home/.claude-switch
mkdir -p "$home/.local/bin"

# A stand-in for Claude Code, so the setup checks find one and so logouts can
# be observed. It records every logout it is asked to do.
cat > "$home/.local/bin/claude" <<'EOF'
#!/bin/sh
case "$*" in
  --version)            echo "9.9.9 (Claude Code)" ;;
  "auth status --json") echo '{"loggedIn": false}'; exit 1 ;;
  "auth logout")        echo "${CLAUDE_CONFIG_DIR##*/}" >> "$HOME/logouts" ;;
esac
EOF
chmod +x "$home/.local/bin/claude"

original='# my zshrc
export PATH="$HOME/.local/bin:$PATH"
'
reset_zshrc() { printf '%s' "$original" > "$home/.zshrc"; }
reset_zshrc
printf '%s' "$original" > "$T/zshrc.original"

# The app, with the bare environment a Finder-launched app gets, a throwaway
# HOME, and a two-minute limit so a hang fails the test instead of stalling it.
app() {
  env -i HOME="$home" USER="$(id -un)" PATH=/usr/bin:/bin:/usr/sbin:/sbin SHELL=/bin/zsh \
    /usr/bin/perl -e 'alarm 120; exec @ARGV' "$bin" "$@"
}
# What a new terminal window with that home resolves `claude` to.
terminal_claude() {
  env -i HOME="$home" PATH=/usr/bin:/bin /bin/zsh -l -c 'source ~/.zshrc; command -v claude'
}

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
exists()  { if [ -e "$1" ]; then echo yes; else echo no; fi; }
same()    { if cmp -s "$1" "$2"; then echo same; else echo different; fi; }
blocks()  { grep -c '>>> claude-switch >>>' "$home/.zshrc"; }

echo "# flags"
app --help >/dev/null 2>&1
check "--help exits 0" 0 "$?"
app --bogus >/dev/null 2>&1
check "an unknown flag exits 2" 2 "$?"

echo "# before installing"
out=$(app --doctor 2>&1)
check    "--doctor exits 1 when nothing is installed" 1 "$?"
contains "--doctor says the shim is missing" "$out" "Shim not installed"
check    "--doctor created nothing" no "$(exists "$root")"

echo "# install"
app --install >/dev/null 2>&1
check "--install exits 0" 0 "$?"
check "the shim is installed and executable"   yes  "$([ -x "$root/bin/claude" ] && echo yes || echo no)"
check "the CLI is installed and executable"    yes  "$([ -x "$root/bin/claude-switch" ] && echo yes || echo no)"
check "the installed shim is the repo's shim"  same "$(same "$root/bin/claude" "$repo/ClaudeSwitch/Resources/shim/claude")"
check "the installed CLI is the repo's CLI"    same "$(same "$root/bin/claude-switch" "$repo/ClaudeSwitch/Resources/shim/claude-switch")"
check "~/.zshrc has one block"                 1    "$(blocks)"
contains "the original lines are still there"  "$(cat "$home/.zshrc")" "$original"
check "a new terminal runs claude through the shim" "$root/bin/claude" "$(terminal_claude)"
cp "$home/.zshrc" "$T/zshrc.installed"
app --install >/dev/null 2>&1
check "installing again changes nothing" same "$(same "$home/.zshrc" "$T/zshrc.installed")"
out=$(app --doctor 2>&1)
check    "--doctor exits 0 once installed" 0 "$?"
contains "--doctor reports ready" "$out" "Ready"

echo "# status"
mkdir -p "$root/profiles/work" "$root/profiles/personal"
echo work > "$root/active"
out=$(app --status 2>&1)
contains "--status shows the active profile" "$out" "active: work"
contains "--status lists the profiles"       "$out" "personal"

echo "# uninstall keeps profiles"
app --uninstall >/dev/null 2>&1
check "--uninstall exits 0" 0 "$?"
check "the scripts are gone"                    no   "$(exists "$root/bin")"
check "~/.zshrc is back to the original"        same "$(same "$home/.zshrc" "$T/zshrc.original")"
check "profiles are kept"                       yes  "$(exists "$root/profiles/work")"
check "the active profile is kept"              work "$(cat "$root/active")"
check "nobody was logged out"                   no   "$(exists "$home/logouts")"

echo "# purge removes everything"
app --install >/dev/null 2>&1
app --purge >/dev/null 2>&1
check "--purge exits 0" 0 "$?"
check "every profile was logged out first"      "personal work" "$(sort "$home/logouts" 2>/dev/null | tr '\n' ' ' | sed 's/ $//')"
check "the whole folder is gone"                no   "$(exists "$root")"
check "~/.zshrc is back to the original"        same "$(same "$home/.zshrc" "$T/zshrc.original")"

echo "# awkward ~/.zshrc files"
printf 'a=1\n\n# >>> claude-switch >>>\nexport PATH="$HOME/.claude-profiles/bin:$PATH"\n# <<< claude-switch <<<\nb=2\n' > "$home/.zshrc"
app --install >/dev/null 2>&1
check "a block pointing elsewhere is replaced, not doubled" 1 "$(blocks)"
check "the old path is gone" 0 "$(grep -c 'claude-profiles' "$home/.zshrc")"
app --uninstall >/dev/null 2>&1

printf 'caf\xe9=1\n' > "$home/.zshrc"
cp "$home/.zshrc" "$T/zshrc.latin1"
app --install >/dev/null 2>&1
check "a ~/.zshrc that is not UTF-8 makes --install fail" 1 "$?"
check "and is left exactly as it was" same "$(same "$home/.zshrc" "$T/zshrc.latin1")"
app --uninstall >/dev/null 2>&1
check "uninstalling still removes the scripts then" no "$(exists "$root/bin")"
check "and still leaves that file alone" same "$(same "$home/.zshrc" "$T/zshrc.latin1")"

rm "$home/.zshrc"
mkdir "$home/dotfiles"
printf '%s' "$original" > "$home/dotfiles/zshrc"
ln -s dotfiles/zshrc "$home/.zshrc"
app --install >/dev/null 2>&1
check "a symlinked ~/.zshrc stays a symlink" yes "$([ -L "$home/.zshrc" ] && echo yes || echo no)"
check "and the file it points to gets the block" 1 "$(grep -c '>>> claude-switch >>>' "$home/dotfiles/zshrc")"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
