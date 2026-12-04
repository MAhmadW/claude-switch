# AGENTS.md

For AI coding agents such as Claude Code and Codex. The usual job here is to
help someone install Claude Switch. Read this before running anything.

## What this is

A macOS menu bar app that switches between Claude Code accounts. Installing
puts a small `claude` wrapper in `~/.claude-switch/bin` and that folder first
on `PATH`. More in [README.md](README.md) and [docs/guide.md](docs/guide.md).

## First

1. Check the Mac: `sw_vers -productVersion` must be 14 or newer, and
   `command -v claude` must find Claude Code.
2. Ask which route the user wants, unless they said:
   - **Build it.** Needs Xcode 16 or newer. Nothing is downloaded and macOS
     shows no warning.
   - **Download a release.** No Xcode needed. The build is not notarized by
     Apple, so the user has to accept a warning.

## Ask before each of these

Say in one sentence what the step changes, and wait for a clear yes.

| Step | What it changes |
|---|---|
| Copying the app to `/Applications` | Adds one app |
| Installing | Copies two scripts to `~/.claude-switch/bin` and adds three lines to the end of `~/.zshrc` |
| Opening an app Apple has not checked | Overrides the macOS block for this one app |
| Removing a profile, uninstalling, `--purge` | Logs accounts out; `--purge` deletes their folders for good |

If your sandbox refuses a step, do not work around it. Give the user the
command to run themselves.

Never read, copy or print credentials: Keychain entries, `.credentials.json`,
or the tokens in `.claude.json`. Nothing here needs them.

## Route 1: build it

```sh
xcodebuild -version                 # 16 or newer
scripts/build.sh Release            # makes build/Release/ClaudeSwitch.app
bash scripts/test-shim.sh           # optional; the last line must say "0 failed"
ditto build/Release/ClaudeSwitch.app /Applications/ClaudeSwitch.app
```

If `xcodebuild` asks for its license, the user runs
`sudo xcodebuild -license accept` themselves. Then go to [Set up](#set-up).

## Route 2: download a release

1. Download the disk image and its checksum into an empty folder:

   ```sh
   gh release download --repo MAhmadW/claude-switch --pattern 'ClaudeSwitch-*.dmg*' --dir "$folder"
   ```

   Without `gh`, the user downloads both files from
   <https://github.com/MAhmadW/claude-switch/releases/latest>. If there is no
   release yet, say so and offer route 1.
2. Check the download, and stop if this does not print `OK`:

   ```sh
   (cd "$folder" && shasum -a 256 -c ClaudeSwitch-*.dmg.sha256)
   ```

3. **Warn the user before going on.** This build is signed ad hoc and is not
   notarized, so Apple has not checked it, and macOS normally refuses to open
   such an app until its owner allows it. Go on only if they agree. A file
   fetched with `gh` or `curl` carries no quarantine mark, so macOS itself may
   show no warning. Yours is then the only one they get.
4. Copy the app out of the image:

   ```sh
   hdiutil attach "$folder"/ClaudeSwitch-*.dmg -nobrowse
   ditto "/Volumes/Claude Switch/ClaudeSwitch.app" /Applications/ClaudeSwitch.app
   hdiutil detach "/Volumes/Claude Switch"
   ```

5. If macOS blocks the first launch, the user allows it under **System
   Settings › Privacy & Security › Open Anyway**. Or, once they have said
   yes, run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/ClaudeSwitch.app
   ```

## Set up

1. `open /Applications/ClaudeSwitch.app`. It has no window and no Dock icon.
   A picture appears in the menu bar.
2. Install, after asking. Either the user clicks the menu bar picture, then
   **Setup needed**, then **Install**, or you run:

   ```sh
   /Applications/ClaudeSwitch.app/Contents/MacOS/ClaudeSwitch --install
   ```

3. Check, in a shell started after the install:

   ```sh
   zsh -lic 'command -v claude; claude-switch doctor'
   ```

   `claude` must resolve to `~/.claude-switch/bin/claude`, and every line
   from `doctor` must start with `ok`. Terminals that were already open, and
   your own session, keep the old `PATH`.

The user's existing login is untouched. It shows up as **Default**. For a
shell other than zsh, see [Other shells](docs/guide.md#other-shells).

## Adding an account

`claude-switch add <name>` creates a profile and starts Claude Code's login.
The login needs a browser and the user, so they run it in their own terminal.
`claude-switch use <name>` then makes it the active account.

## Changing the code

- Build with `scripts/build.sh`. Test with `bash scripts/test-shim.sh` and
  `bash scripts/test-installer.sh`; the second needs a Debug build.
- The shell scripts in `ClaudeSwitch/Resources/shim/` are POSIX `sh` and must
  pass `dash -n`.
- Never test an install against the real home folder. The tests use a
  throwaway `HOME`; do the same.
- [docs/architecture.md](docs/architecture.md) explains the design.
