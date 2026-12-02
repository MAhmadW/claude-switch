# Architecture

How Claude Switch is put together and why. For using it, see the
[guide](guide.md). For the facts about Claude Code it relies on, see
[How Claude Code accounts work](claude-code-accounts.md).

## Goal and ground rules

Let one Mac use several Claude Code accounts, and switch between them from the
menu bar.

- **Never handle a login.** Claude Code does the logging in, the token
  renewal and the Keychain storage. Claude Switch reads no secret, stores
  none, and passes none along.
- **Ask for nothing special.** No Keychain dialog, no administrator password,
  no background service.
- **Leave the existing login alone.** `~/.claude` is never moved, logged out
  or deleted.
- **Keep working without the app.** Switching must not depend on the app
  running.

## The idea in one picture

```
 menu bar app ──writes──▶ ~/.claude-switch/active        "work"
                                    │
 you type: claude ──▶ ~/.claude-switch/bin/claude         the shim
                         reads active, or $CLAUDE_SWITCH_PROFILE
                         export CLAUDE_CONFIG_DIR=~/.claude-switch/profiles/work
                         exec the real binary
                                    │
                                    ▼
                      ~/.local/bin/claude                 Claude Code, untouched
                         config:   ~/.claude-switch/profiles/work/.claude.json
                         Keychain: Claude Code-credentials-<hash of that path>
```

Claude Code already keeps one login per config directory. So the whole product
is: a folder per account, a file naming the active one, a script that turns
that name into an environment variable, and an app to manage the folders and
the file.

## On disk

```
~/.claude-switch/
  bin/claude            the shim
  bin/claude-switch     the command-line tool
  active                one line: a profile name, or "default"
  profiles/<name>/      one config directory per account
~/.zshrc                three marked lines that put bin/ first on PATH
```

- **"default" is not a folder.** It means "set nothing", which is the
  original login in `~/.claude`.
- **Profiles have their own subfolder**, so a profile can be called anything
  without clashing with `bin` or `active`. Names are letters, digits, dot,
  underscore and hyphen, start with a letter or digit, and are at most 32
  characters. Only `default` is reserved.
- **Everything carries the tool's own name**: the folder, and the variables
  `CLAUDE_SWITCH_PROFILE`, `CLAUDE_SWITCH_DEBUG` and `CLAUDE_SWITCH_HOME`.
  Shorter names such as `CLAUDE_PROFILE` are ones Claude Code might claim for
  itself one day.
- **`CLAUDE_SWITCH_HOME`** moves the whole folder. The app and both scripts
  honour it. The tests rely on it.

The path of a profile's folder is fixed for good once someone has logged in
there, because Claude Code derives the Keychain entry's name from it. That is
why the layout was settled before the first release.

## The shim

`ClaudeSwitch/Resources/shim/claude`, about a hundred lines of POSIX shell.

1. **A config directory you set yourself wins.** If `CLAUDE_CONFIG_DIR` is
   already in the environment, the shim changes nothing.
2. **Otherwise it picks a profile:** `CLAUDE_SWITCH_PROFILE` if set, else the
   name in the `active` file, else default.
3. **It checks the name.** A name that breaks the rules, or has no folder,
   gets a warning on standard error and falls back to default. A typo should
   not stop `claude` from starting.
4. **It sets `CLAUDE_CONFIG_DIR`** to `<root>/profiles/<name>`, always built
   the same way: absolute, no trailing slash. For default it sets nothing.
5. **It pins the choice** by exporting `CLAUDE_SWITCH_PROFILE` with the name
   it settled on, `default` included.
6. **It finds the real `claude`:** the first executable of that name along
   `PATH` that is neither the shim itself nor a copy of it. Copies are
   recognised by a marker on the script's second line. The search happens on
   every run, because Claude Code's updater moves the binary to a new
   versioned path. If nothing is found it tries `~/.local/bin/claude`, then
   gives up with exit status 127.
7. **It hands over with `exec`.** The shell process becomes Claude Code.
   Nothing stays in between, so exit codes, signals and keyboard input behave
   as if the shim were not there.

### Why the choice is pinned

Without step 5 there is a gap. Start a session on default, switch the active
profile to `work`, and then let that session run `claude` again, as a script
or a hook might. The inner `claude` goes through the shim, finds no config
directory in its environment, reads the `active` file, and runs as `work`
inside a default session.

Named profiles never had the gap, because their config directory is inherited.
Exporting the choice closes it for default too. Under rule 1 the shim also
drops an inherited pin that no longer matches the config directory, so the
variable never says something false. A script can read it to learn which
profile it is running under.

### The command-line tool

`ClaudeSwitch/Resources/shim/claude-switch` is a separate script, so the shim
stays small. It lists profiles, sets the active one, and runs Claude Code's own
`auth login` and `auth logout` for a profile. It sets both variables itself
when it does, so it works whether or not the shim is on `PATH`.

Both scripts are plain `/bin/sh` rather than compiled programs, so anyone can
read exactly what stands between them and `claude`.

## The app

SwiftUI, macOS 14 or newer. It is a single menu bar item with a panel and has
no Dock icon. It is not sandboxed, because it edits `~/.zshrc`, starts other
programs and asks Terminal to open windows.

### The parts

| File under `ClaudeSwitch/` | What it does |
|---|---|
| `Services/Paths.swift` | Every location, built the way the shim builds it. The name rule |
| `Models/Profile.swift` | A profile, the account details read from its config file, and Claude Code's login answer |
| `Models/DoctorReport.swift` | The result of the setup checks |
| `Services/ProfileStore.swift` | The one source of truth the views observe. Lists profiles, tracks the active one and performs every change |
| `Services/ProcessRunner.swift` | Runs a command off the main thread, collects its output, and stops it at a deadline |
| `Services/ClaudeCLI.swift` | Finds the real Claude Code and runs it for a profile |
| `Services/KeychainProbe.swift` | Works out the name of a profile's Keychain entry and asks whether it exists |
| `Services/ShimInstaller.swift` | Installs and removes the scripts and the lines in `~/.zshrc`. Runs the setup checks |
| `Services/TerminalLauncher.swift` | Opens a Terminal window that runs a login, or that is pinned to a profile |
| `Services/DirectoryWatcher.swift` | Notices changes made outside the app |
| `Services/LaunchAtLogin.swift` | The system's login item service |
| `Services/HeadlessCommands.swift` | The flags that let the app's binary work from a terminal |
| `Views/Navigation.swift` | The list of screens, and the back and icon buttons |
| `Views/PillButtonStyle.swift` | The look of every button |
| `Views/MenuBarIcon.swift` | The menu bar picture, drawn in code |
| `Views/MenuContentView.swift` | The panel: one screen at a time |
| `Views/ProfileListView.swift`, `ProfileRowView.swift` | The list and its rows |
| `Views/AddProfileView.swift`, `RemoveProfileView.swift` | The new-profile form and the remove confirmation |
| `Views/SetupView.swift`, `UninstallView.swift` | Install status, repair, preferences, and uninstalling |

Views never touch files or run commands. They read the store and call it.

### What happens when you…

- **Switch.** The store writes the name to `active` by replacing the file in
  one step, so a `claude` starting at that instant never reads half a name.
- **Add a profile.** The store checks the name and creates the folder. Then
  Terminal is asked to run Claude Code's login for it. Login needs a browser
  and sometimes a pasted code, so it always happens in a real terminal. When
  Claude Code writes the profile's config file, the watcher notices and the
  row updates.
- **Log out.** The store runs `claude auth logout` for that profile, calling
  the real binary directly. Claude Code deletes its own Keychain entry.
- **Remove.** Log out as above, then move the folder to the Trash. If it was
  active, default becomes active.
- **Open the panel.** The store reads the folders again, repeats the setup
  checks if they are over a minute old, and refreshes each profile's login
  state, also at most once a minute.

### Knowing whether a profile is logged in

There are three sources, in rising order of trust:

1. **`oauthAccount` in the profile's `.claude.json`.** It is used for the
   email address shown, and never as proof.
2. **Whether the Keychain entry exists.** Quick, and needs no Claude Code
   process. The app works out the entry's name the way Claude Code does and
   asks the Keychain for its attributes only.
3. **`claude auth status`.** Claude Code's own answer, which settles it.

A row shows "Checking…" until the second or third has answered, rather than
guessing.

### The setup checks

Six checks follow the chain from "the files are on disk" to "a new terminal
really runs `claude` through the shim":

1. The shim is installed, and is the version this app ships.
2. The command-line tool is installed. Its absence is only a warning.
3. `~/.zshrc` has the three lines, exactly as the app would write them.
4. The login shell is zsh. Otherwise a warning, since only zsh is set up.
5. A new zsh login shell, with `~/.zshrc` read, resolves `claude` to the shim.
   This is the check that proves the `PATH` order.
6. The real Claude Code is found and reports a version.

### Editing `~/.zshrc`

The three lines sit between two marker comments, so the app can find them
again and remove exactly what it added.

- The file is read, changed in memory, and written back by replacing it in
  one step. It is never left half written.
- A symlinked `~/.zshrc` is followed first, so the link survives and the real
  file is the one replaced. Permissions are kept.
- A file that is not UTF-8 is refused outright. Rewriting it could damage it.
- If the markers are present but the line between them differs, the old lines
  are removed and the right ones added at the end. They go last so they win
  over anything else in the file that also puts a folder first.

### Running from a terminal

Given a flag such as `--doctor` or `--install`, the app does that one job and
exits before any of its interface starts. Only double-dash flags count,
because macOS and Xcode hand apps single-dash arguments of their own.

The work needs the main thread's queue, so the main thread is parked with
`dispatchMain()` rather than blocked. Blocking it there would deadlock.

### Threads

The store lives on the main actor. Everything slow, meaning any other program
the app starts, runs through `ProcessRunner` on a background queue and is
awaited. The directory watcher calls back on the main actor after a quarter
of a second of quiet, so a burst of file changes causes one reload.

## Build and test

- **The Xcode project** has one target and one synchronized folder. Whatever
  is in `ClaudeSwitch/` belongs to the app: Swift files are compiled, and
  anything else, including the two scripts, is copied into the bundle.
- **`scripts/build.sh`** wraps `xcodebuild` and takes the version from the
  `VERSION` file.
- **`scripts/test-shim.sh`** runs the two scripts against a stand-in `claude`
  in a throwaway folder.
- **`scripts/test-installer.sh`** drives the built app through its flags
  against a throwaway home folder.

Because the scripts are tested as files and the app installs those same
files, what is tested is what ships.

## What it reads, writes and runs

- **Reads:** the profile folders, each `.claude.json` for the account details
  only, `~/.zshrc`, and the attributes of Keychain entries, never their
  contents.
- **Writes:** inside `~/.claude-switch`, and its three lines in `~/.zshrc`.
- **Runs:** `zsh`, to see what a new terminal sees. `security`, for the
  attribute check. The real `claude`, for its version, login status and
  logout. Terminal, through a request macOS asks you to approve once.

It never calls the Keychain's programming interface, and never sees a token.

## Limits

- **Terminal only.** The Claude desktop app and editor extensions bring their
  own copy of Claude Code and do not go through the shim.
- **New sessions only.** A switch applies to `claude` processes started
  afterwards.
- **Profiles start empty.** Settings, skills and plugins are not copied from
  the default login.
- **zsh only**, for the automatic `PATH` setup.
- **It leans on Claude Code's naming of Keychain entries.** If that changed,
  the quick Keychain check would stop recognising logins. Logins themselves
  would keep working, since Claude Code does all the storing and reading, and
  `claude auth status` would still give the right answer.
