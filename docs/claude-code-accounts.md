# How Claude Code accounts work on the terminal

This explains what a Claude Code login consists of, where it is kept, and the
ways there are to use more than one account. Claude Switch builds on it; the
[guide](guide.md) covers using the app itself.

Everything here was checked against Claude Code 2.1.331 on macOS in December
2026, by running it and by reading the installed program. The commands are
public. The storage details are Claude Code's own business and can change
between versions.

## What a login is made of

A login is three things, and all three belong to one **config directory**.

### The config directory

`~/.claude` unless the `CLAUDE_CONFIG_DIR` environment variable names another
folder. It holds your settings, your own `CLAUDE.md`, skills, plugins,
commands, the history of every session, and the state Claude Code keeps
between runs.

### The config file, `.claude.json`

- **Where:** `~/.claude.json` normally. When `CLAUDE_CONFIG_DIR` is set, the
  file lives inside that folder instead.
- **What:** an `oauthAccount` block with the account's email address,
  organisation and plan details, flags for the welcome steps you have
  completed, a section per project folder with its trust and tool permissions,
  and many caches.
- **No secrets.** The file identifies the account but cannot log in as it.

The `oauthAccount` block is a hint, not proof of a login. Claude Code can be
told who the account is through its environment, which is how an app that
embeds it passes the account along. Started that way in a fresh folder, it
writes the block before anyone has logged in there. In a test, a new folder got
the block when Claude Code was run from inside another Claude session, and did
not when run from a clean environment. The reliable answer comes from
`claude auth status`.

### The credential

The login itself: an access token, a refresh token, and when they expire.

- **On macOS** it is an entry in your login Keychain. The service name is
  `Claude Code-credentials` and the account name is your user name. Claude
  Code stores and reads it by running the system's `security` tool.
- **Elsewhere, or when the Keychain is locked**, it falls back to a file,
  `.credentials.json` in the config directory, readable only by you, and
  warns that the credentials are stored in plain text.

**One entry per config directory.** This is the fact everything else rests on.
When `CLAUDE_CONFIG_DIR` is set, the service name gains a suffix:

```
Claude Code-credentials-<first 8 hex characters of SHA-256 of the folder path>
```

So each config directory has its own Keychain entry, and two folders never
overwrite each other's login.

The suffix is computed from the path exactly as written. `/Users/you/work`
and `/Users/you/work/` give different suffixes, so Claude Code would treat
them as two different logins. Anything that sets the variable has to write the
path the same way every time.

A second variable, `CLAUDE_SECURESTORAGE_CONFIG_DIR`, appears in the program
and chooses which folder the suffix is computed from. It is undocumented and
Claude Switch does not use it.

**Refreshing.** Claude Code renews the access token by itself and writes the
entry again. Anything that swaps the entry from outside can collide with that.

**Who may read it.** A Keychain entry created through the `security` tool
lists that tool as trusted. A program that asks for the secret through the
Keychain's programming interface is not on the list, so macOS asks the user
first. This was not put to the test here, because Claude Switch never reads
the secret at all. It only asks whether an entry exists, which reads no
secret and shows no dialog:

```sh
security find-generic-password -s "Claude Code-credentials"
```

## The commands

```sh
claude auth login      # --claudeai (default), --console, --sso, --email <address>
claude auth status     # --json (default) or --text; exits 1 when logged out
claude auth logout     # also deletes the Keychain entry
claude setup-token     # a long-lived token, for subscribers
```

Inside a session, `/login`, `/logout` and `/status` do the same.

`claude auth status --json` prints `loggedIn`, `email`, `orgName`,
`subscriptionType`, `configDirectory` and a few more. It still prints them
when its exit status is 1.

A credential given through the environment wins over the stored login:
`CLAUDE_CODE_OAUTH_TOKEN`, which is what `claude setup-token` produces, or
`ANTHROPIC_API_KEY` for API billing instead of a subscription. Settings can
also name an `apiKeyHelper`, a script that prints a key.

## What `CLAUDE_CONFIG_DIR` changes

**Moves with it:** `.claude.json`, settings, skills, plugins, commands, your
own `CLAUDE.md`, session history and `/resume`, and the Keychain entry. A
fresh folder therefore behaves like a fresh install: the welcome steps run
again, and so does the question whether Claude may work in each project
folder.

**Stays the same:** everything inside your repositories, such as `.claude/`,
`CLAUDE.md` and `.mcp.json`. The Claude desktop app and editor extensions are
also unaffected, because they bring their own copy of Claude Code and do not
read your shell's environment.

## Ways to use more than one account

### Log out and log in again

`claude auth logout`, then `claude auth login`. Nothing to set up, but every
switch is a trip through the browser, and only one account exists at a time.

### One config directory per account, by hand

```sh
alias claude-work='CLAUDE_CONFIG_DIR=$HOME/.claude-work claude'
```

Complete separation, Keychain entry included, and two accounts can run side
by side in two terminals. The cost is that you manage the variable yourself.
Anything that starts `claude` without your alias uses the default login, and
settings and skills are kept once per folder.

### A shim on `PATH`

A small script named `claude`, placed ahead of the real one on `PATH`, reads
which account is active, sets `CLAUDE_CONFIG_DIR`, and runs the real program.
This is the previous method with the bookkeeping done for you: one switch
changes the account for every new `claude`, and a single terminal can still be
given its own. No credential passes through anything but Claude Code. This is
what Claude Switch does.

### Swap the Keychain entry

Save each account's entry, and write back the one you want, along with the
matching `oauthAccount` block in `~/.claude.json`. Settings, history and
project permissions are shared between accounts, which is sometimes the point.

It is the fragile option. It collides with Claude Code renewing its token, a
saved copy goes stale once the token has been renewed, a running session can
find itself on the other account partway through, and the tool doing the
swapping holds your logins.

### A long-lived token in the environment

`claude setup-token` prints a token, and `CLAUDE_CODE_OAUTH_TOKEN=… claude`
uses it instead of the stored login. It is meant for scripts and automation.
The config directory is still shared, so `.claude.json` may describe a
different account from the one in use, and the token has to be kept somewhere
safe.

### Separate user accounts

A second macOS user, or a container, separates everything. It also means
switching your whole desktop.

### Side by side

| Method | Settings and history | Touches logins | Two accounts at once | Setup |
|---|---|---|---|---|
| Log out and in | shared | no | no | none |
| Config directory by hand | separate | no | yes | aliases |
| Shim on `PATH` | separate | no | yes | install once |
| Swap the Keychain entry | shared | yes | no | scripts |
| Token in the environment | shared | you hold the token | yes | token handling |

## Recipes

Whether a login is stored for the default config directory, without reading
it:

```sh
security find-generic-password -s "Claude Code-credentials"
```

The service name Claude Code uses for a given folder:

```sh
printf 'Claude Code-credentials-%s\n' "$(printf %s "$HOME/.claude-switch/profiles/work" | shasum -a 256 | cut -c1-8)"
```

Who a folder is logged in as:

```sh
CLAUDE_CONFIG_DIR="$HOME/.claude-switch/profiles/work" claude auth status
```

With Claude Switch installed, which account a shell would use, and why:

```sh
CLAUDE_SWITCH_DEBUG=1 claude --version
```
