# Claude Switch

A macOS menu bar app and bundled command-line tool for switching between
Claude Code accounts.

## How it works

Claude Code keeps a separate login for each config directory. Claude Switch
gives every account its own directory and puts a small `claude` wrapper, a
"shim", first on your `PATH`. The shim points Claude Code at the active
account's directory and then runs the real `claude`.

Claude Switch never reads or stores credentials. Claude Code keeps handling
login, token refresh and the Keychain for each account.

### The sly shim

A shim is a small program that stands in front of another program and shares
its name. When you type a command, your shell searches the directories listed
in `PATH` from left to right and runs the first match. Claude Switch installs
a short shell script called `claude` in `~/.claude-switch/bin` and places
that directory at the front of `PATH`, so the script is found before the real
Claude Code binary.

The real binary is never moved, renamed or modified. Version managers such as
pyenv and rbenv use the same technique.

## Requirements

- macOS 14 or newer
- [Claude Code](https://code.claude.com) installed

## Install

With Claude Code or Codex, open this folder and ask it to install Claude
Switch. [AGENTS.md](AGENTS.md) walks it through building the app or
downloading a release. By hand, follow the [guide](docs/guide.md).

## Development

Needs Xcode 16 or newer.

```sh
scripts/build.sh                 # Debug build: build/Debug/ClaudeSwitch.app
scripts/build.sh Release         # Release build
bash scripts/test-shim.sh        # tests for the shim and the CLI
bash scripts/test-installer.sh   # tests for install and uninstall; needs a build
```

The app's version is the one line in `VERSION`.

## Docs

- [Guide](docs/guide.md): build, install, run, test, uninstall
- [How Claude Code accounts work](docs/claude-code-accounts.md): what a login is, and the ways to switch
- [Architecture](docs/architecture.md): how Claude Switch is built, and why
- [Releasing](docs/releasing.md): building the disk image

## Plans

Ideas that are not built. Both are on hold.

- [Usage per profile](docs/plans/usage-per-profile.md)
- [Signing and notarization](docs/plans/signing-and-notarization.md)
