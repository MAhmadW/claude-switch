# Guide: build, install, run, test, uninstall

Claude Switch is a menu bar app plus two shell scripts. This guide covers its
whole life on one Mac, in the order you would meet it.

## Requirements

- macOS 14 or newer.
- Xcode 16 or newer to build, with its license accepted once:

  ```sh
  sudo xcodebuild -license accept
  ```

- Claude Code installed, so that `claude` works in a new terminal window. The
  native install at `~/.local/bin/claude` is the one this was tested with.
- zsh as your login shell, which is the macOS default. Other shells work with
  one line added by hand; see [Other shells](#other-shells).

No Apple developer account is needed. The app is signed ad hoc, for local use.

## Build

### From the command line

```sh
scripts/build.sh              # Debug build
scripts/build.sh Release      # Release build
VERBOSE=1 scripts/build.sh    # show the full xcodebuild output
```

The app lands in `build/<configuration>/ClaudeSwitch.app`. The `build` folder
is ignored by git.

- The version comes from the one line in `VERSION`.
- The build is for this Mac's processor. For one that runs on both Apple
  silicon and Intel: `ARCHS="arm64 x86_64" scripts/build.sh Release`.
- Anything after the configuration goes straight to `xcodebuild`, for example
  `scripts/build.sh Release CURRENT_PROJECT_VERSION=42`.

### From Xcode

```sh
open ClaudeSwitch.xcodeproj
```

Press Run. No team has to be chosen. A build started from Xcode uses the
version stored in the project rather than the `VERSION` file.

### What is in the app bundle

- `Contents/MacOS/ClaudeSwitch` is the app. It also works as a command-line
  tool; see [The app's own flags](#the-apps-own-flags).
- `Contents/Resources/claude` and `Contents/Resources/claude-switch` are the
  two scripts the app installs. Their sources are in
  `ClaudeSwitch/Resources/shim/`, so edit them there.
- `Contents/Info.plist` hides the Dock icon and holds the sentence macOS shows
  the first time the app asks to control Terminal.

### Where to keep the app

It runs from anywhere. If you want it to start at login, copy it to
`/Applications` first and turn the option on from that copy. macOS remembers
the app's location, and a build folder that gets rebuilt is a poor target.

## Install

Building changes nothing on your system. Installing changes two things:

1. It copies the two scripts to `~/.claude-switch/bin`.
2. It adds three lines to the end of `~/.zshrc`, so that folder is searched
   first:

   ```sh
   # >>> claude-switch >>>
   export PATH="$HOME/.claude-switch/bin:$PATH"
   # <<< claude-switch <<<
   ```

Your existing Claude Code login is not touched. It shows up as **Default** and
keeps working exactly as before.

### From the app

1. Launch the app. Its picture appears in the menu bar, and the bottom of its
   panel says **Setup needed**.
2. Click that, then **Install**.
3. Open a new terminal window. Windows that were already open keep their old
   `PATH`.
4. Check:

   ```sh
   command -v claude        # ~/.claude-switch/bin/claude
   claude-switch doctor     # every check starts with "ok"
   claude --version         # still Claude Code's own version
   ```

The Setup screen now says **Ready**.

### From a terminal

```sh
build/Debug/ClaudeSwitch.app/Contents/MacOS/ClaudeSwitch --install
```

This does the same as the button and prints the setup checks afterwards.

### What the installer is careful about

- Installing twice changes nothing the second time.
- If the three lines are already there but point somewhere else, they are
  replaced, not doubled.
- A `~/.zshrc` that is a symlink into a dotfiles folder stays a symlink. The
  file it points to is the one changed.
- The file is replaced in one step and keeps its permissions.
- A `~/.zshrc` that is not UTF-8 text is left alone, and you are told which
  line to add yourself.
- Uninstalling removes exactly those three lines and the blank line before
  them. Everything else in the file is left as it was.

### Other shells

Only `~/.zshrc` is set up automatically. For another shell, put the same
`PATH` line in that shell's own startup file. Setup then shows a warning
instead of an error for the shell check.

### Permissions macOS will ask for

- **Automation, to control Terminal.** Asked once, the first time the app
  opens a Terminal window for you. If you decline, turn it on later under
  System Settings › Privacy & Security › Automation.
- Nothing else. The app never asks for Keychain access, because it never
  reads a login.

## Run

### Switching

The panel lists **Default** first, then your profiles. The one with the check
mark is active. Click another to switch.

From then on, every `claude` you start, in any terminal, uses that account.
Sessions that are already running keep the account they started with.

Switching does not depend on the app. It writes the profile's name to
`~/.claude-switch/active`, and the shim reads that file. You can quit the app
and everything keeps working.

### Adding an account

1. Click **Add Profile…** and type a name: letters, digits, dot, underscore
   and hyphen, starting with a letter or digit, at most 32 characters.
   `default` is taken.
2. Click **Create & Log In**. The app creates
   `~/.claude-switch/profiles/<name>/` and opens a Terminal window that runs
   Claude Code's own login for that folder.
3. Finish the login in the browser. The profile's row then shows the account.
   If it still says "Not logged in", press the refresh arrow.

A new profile starts empty. Claude Code treats it as a fresh install: it runs
its welcome steps once, asks again whether it may work in each folder, and
keeps separate settings, skills, plugins and history for it.

### A profile's menu

The **…** on each row offers:

| Item | What it does |
|---|---|
| New Terminal with This Profile | Opens a Terminal window in which `claude` always uses this profile, whatever the active one is |
| Log In… / Log In Again… | Runs Claude Code's login for this profile in a Terminal window |
| Log Out | Runs Claude Code's logout for this profile |
| Show Folder | Reveals the profile's folder in Finder |
| Remove… | Logs the profile out, then moves its folder to the Trash |

Default offers only the first and the fourth. The app never logs out of or
removes your original login.

### A profile's folder

Each profile lives in `~/.claude-switch/profiles/<name>`. Don't rename or
move that folder: Claude Code ties the login to the path, so the profile
would show up logged out.

A removed profile stays in the Trash until you empty it. To bring it back,
move the folder to `~/.claude-switch/profiles/<name>` and log in again. Its
sessions, settings and history come back with it.

### One terminal, one profile

To use a profile in a single terminal without changing the active one:

```sh
export CLAUDE_SWITCH_PROFILE=work    # for the rest of this shell
CLAUDE_SWITCH_PROFILE=work claude    # or for one command
```

This is what **New Terminal with This Profile** sets up for you. It is the way
to run two accounts side by side.

### Sessions keep their account

When the shim starts Claude Code, it also records the choice it made in the
session's environment. Anything that session starts inherits it. So if Claude
runs `claude` itself, or a hook or script does, that inner `claude` uses the
same account as the session around it, even if you switched the active profile
in the meantime.

To see which profile a shell will use, and why:

```sh
claude-switch current
CLAUDE_SWITCH_DEBUG=1 claude --version
```

The shim decides in this order and stops at the first that applies:

1. `CLAUDE_CONFIG_DIR`, if you set it yourself. The shim leaves it alone.
2. `CLAUDE_SWITCH_PROFILE`.
3. The name in `~/.claude-switch/active`.
4. Otherwise Default: your original login in `~/.claude`.

### From the shell

Installing also gives you `claude-switch`:

| Command | What it does |
|---|---|
| `claude-switch list` | Shows the profiles, with `*` on the active one and each account's email |
| `claude-switch current` | Prints the profile `claude` uses in this shell |
| `claude-switch use <name>` | Makes a profile active. `default` goes back to your original login |
| `claude-switch add <name>` | Creates a profile and starts the login |
| `claude-switch login <name>` | Logs in to an existing profile |
| `claude-switch logout <name>` | Logs a profile out |
| `claude-switch remove <name>` | Asks, logs the profile out, then moves its folder to the Trash |
| `claude-switch doctor` | Checks the installation |

One difference from the app: the email in `list` is what Claude Code last
wrote down for that profile, not a live check.

### The app's own flags

The app's binary does one job and exits when given a flag:

```sh
APP=build/Debug/ClaudeSwitch.app/Contents/MacOS/ClaudeSwitch

"$APP" --doctor       # the setup checks; exits 1 if anything is wrong
"$APP" --status       # profiles, and whether each is logged in
"$APP" --install      # same as the Install button
"$APP" --uninstall    # remove the scripts and the PATH lines; keep profiles
"$APP" --purge        # uninstall, then log out and delete every profile
"$APP" --help
```

`--purge` deletes profile folders for good.

### Preferences

On the Setup screen:

- **Show profile name in menu bar** puts the active profile's name next to
  the picture.
- **Launch at login** starts the app when you log in to the Mac.

## Test

### The shim and the CLI

```sh
bash scripts/test-shim.sh
```

Expected last line: `55 passed, 0 failed`.

The script sets up a throwaway folder with a stand-in `claude` that prints
what it was given. It covers which profile wins in each situation, bad names
and missing folders, a session keeping its account, arguments and exit codes
passing through, finding the real binary, and every `claude-switch` command.

### Install and uninstall

```sh
scripts/build.sh && bash scripts/test-installer.sh
APP=build/Release/ClaudeSwitch.app bash scripts/test-installer.sh
```

Expected last line: `36 passed, 0 failed`.

This drives the built app through its flags against a throwaway home folder.
It covers installing, installing twice, the setup checks before and after,
uninstalling with profiles kept, purging, and the awkward `~/.zshrc` cases:
lines pointing elsewhere, a file that is not UTF-8, and a symlink. Your real
home, `~/.zshrc` and login items are not touched.

### By hand, end to end

1. Before installing, `"$APP" --doctor` exits 1 and says the shim is not
   installed.
2. Install. In a new terminal, `command -v claude` prints the shim's path,
   and `claude auth status` still reports your original account.
3. Add a profile, say `work`, and log in with a second account. Claude Code
   now has a second Keychain entry, which you can confirm without reading it:

   ```sh
   security find-generic-password -s "Claude Code-credentials-$(printf %s "$HOME/.claude-switch/profiles/work" | shasum -a 256 | cut -c1-8)"
   ```

   The original entry, `Claude Code-credentials`, is still there as well.
4. Make `work` active. In a new terminal, `claude auth status` reports the
   second account, and `CLAUDE_SWITCH_PROFILE=default claude auth status`
   reports the first. A session that was already open is unaffected.
5. Remove `work`. Its folder is in the Trash, the Keychain entry is gone, and
   Default is active.

### If something is off

- **"Terminal doesn't use the shim yet"** right after installing: open a new
  terminal window. If a fresh window still finds another `claude` first,
  something later in `~/.zshrc` puts a folder ahead of the shim's. Move the
  three `claude-switch` lines to the end of the file.
- **"Shell entry is out of date"**: the three lines point at another folder.
  Open Details and click Repair.
- **No Terminal window opens**: allow the app under System Settings ›
  Privacy & Security › Automation.
- **A row says "Not logged in" after you logged in**: press the refresh
  arrow. The answer comes from Claude Code and takes about a second per
  profile.
- **"Claude Code not found"**: the check looks along a new terminal's `PATH`,
  then in `~/.local/bin`, `/opt/homebrew/bin` and `/usr/local/bin`.
- **`claude` used an account you did not expect**: run
  `CLAUDE_SWITCH_DEBUG=1 claude --version` in that shell. It names the profile
  and where the choice came from.

## Uninstall

### From the app

Open Setup and click **Uninstall…**.

Leave **Also remove profiles** off to keep your profiles and their logins, so
that installing again brings everything back. Turn it on to log each profile
out and move its folder to the Trash.

Either way the app removes `~/.claude-switch/bin`, its three lines in
`~/.zshrc`, and its entry under Login Items. Open a new terminal afterwards.
To remove the app itself, quit it and move it to the Trash.

### From a terminal

```sh
"$APP" --uninstall    # keep profiles
"$APP" --purge        # log out and delete every profile too
```

### By hand

If the app is already gone:

```sh
# 1. Optional: log each profile out, so Claude Code deletes its Keychain entry.
for dir in ~/.claude-switch/profiles/*/; do
  [ -d "$dir" ] || continue
  CLAUDE_CONFIG_DIR="${dir%/}" ~/.local/bin/claude auth logout
done

# 2. Delete the three lines between the claude-switch markers in ~/.zshrc.

# 3. Remove the folder.
rm -rf ~/.claude-switch

# 4. Forget the app's preferences.
defaults delete com.mahmadw.ClaudeSwitch
```

None of these steps touches your original login in `~/.claude` or its
Keychain entry.
