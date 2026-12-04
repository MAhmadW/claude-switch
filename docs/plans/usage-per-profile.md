# Plan: usage per profile

**Status: on hold.** Nothing here is built. The idea was researched on
30 October 2026 and set aside. The data source was checked again on
2 December 2026 with Claude Code 2.1.331 and still works as described.
Anthropic calls the report's shape experimental, so check it once more before
building.

## Goal

For every logged-in profile, show how much of each usage limit is used and
when it resets: the current session window, the weekly limit, any weekly limit
for a single model, and extra-usage credits.

The ground rule from the [architecture](../architecture.md) stays: Claude Switch
never reads or holds a login.

## Where the numbers come from

Claude Code's `/usage` screen asks Anthropic for the account's usage, using
its own login. Run without a terminal interface, the same command hands the
answer back as data:

```sh
CLAUDE_CONFIG_DIR="$HOME/.claude-switch/profiles/work" \
  claude -p "/usage" --output-format stream-json --verbose < /dev/null
```

One of the lines it prints carries a `usage_report`. Its shape, with made-up
numbers:

```json
{
  "session": { "total_cost_usd": 0, "model_usage": {} },
  "rate_limits": {
    "limits": [
      { "kind": "session", "group": "session", "percent": 32,
        "resets_at": "2026-12-02T18:00:00+00:00",
        "scope": null, "severity": "normal", "is_active": true },
      { "kind": "weekly_all", "group": "weekly", "percent": 8,
        "resets_at": "2026-12-07T05:00:00+00:00",
        "scope": null, "severity": "normal", "is_active": false },
      { "kind": "weekly_scoped", "group": "weekly", "percent": 41,
        "resets_at": "2026-12-07T05:00:00+00:00",
        "scope": { "model": { "display_name": "Example" }, "surface": null },
        "severity": "normal", "is_active": false }
    ],
    "extra_usage": { "is_enabled": true, "monthly_limit": null,
                     "used_credits": 0, "utilization": null, "currency": "USD" }
  }
}
```

What matters about it:

- **One row per limit**, each with a percentage, a reset time and a severity.
  That is everything the display needs.
- **The kinds are open-ended.** The row for a single model did not appear in
  October and does now. Code reading this must accept kinds it has not seen
  and show them under a plain label.
- **It costs nothing in usage.** No model is called. The result reports a
  cost of zero and zero turns. It is one request to Anthropic, and takes a
  second or two, most of it starting the program.
- **It is the profile's own login doing the asking**, because Claude Code
  runs with that profile's config directory.

Flags that keep the probe from having side effects: `--strict-mcp-config`
starts no MCP servers, and `--no-session-persistence` writes no session
history. The probe should run from a scratch folder,
`~/.claude-switch/usage-probe/`, so that nothing lands in a real project.
`< /dev/null` matters: without it Claude Code waits three seconds for input.

Two alternatives were considered:

- **The status line.** Claude Code can pass usage figures to a status line
  script while a session runs. That is free, but it only reports while a
  session is active, covers fewer limits, and means taking over the user's
  status line setting. It could add to the picture later.
- **Asking Anthropic directly** with the token from the Keychain. It would
  work, and it would mean the app handles logins. Rejected for that reason.

## Does it contact Anthropic?

Yes: one request per logged-in profile per refresh, made by Claude Code. The
plan is to refresh only when:

1. the panel opens and the saved figures for a profile are older than five
   minutes, or
2. the user presses refresh, or
3. a timer fires every fifteen minutes for the active profile only. This
   would be an option, off by default, tied to showing usage in the menu bar.

Probes would run one at a time, give up after thirty seconds, and skip
profiles that are not logged in. The last figures would be saved to disk, so
the panel shows numbers at once and updates them in place.

## What it would look like

One more line under each profile:

```
work   Team                                        …
you@example.com    Session ▮▮▮▯▯▯▯▯ 32%   Week ▮▯▯▯▯▯▯▯ 8%
```

- Two small bars for the session and the weekly limit, coloured by severity.
- A short note for whichever limit is closest to full, such as "resets in
  2 h 10 m".
- Clicking the line opens the full list: every limit with its exact reset
  time, and extra-usage credits where the account has them.
- A profile that is not logged in shows no usage line. A failed probe shows
  "Usage unavailable" with the reason.
- Optionally, the active profile's session percentage next to its name in the
  menu bar.

## How it would be built

| New file under `ClaudeSwitch/` | What it would do |
|---|---|
| `Models/UsageReport.swift` | The limits, the extra-usage figures, and when they were fetched |
| `Services/UsageProbe.swift` | Builds and runs the command above for a profile, and reads the report out of what it prints. Reading is kept separate from running, so it can be tested with a saved sample |
| `Services/UsageCache.swift` | Saves and loads the last figures, in `~/.claude-switch/cache/` |
| `Views/UsageBarsView.swift` | The line under a profile, and the full list |

The profile store would gain the figures per profile and a `refreshUsage`
action, built like its existing login refresh. Setup would gain the toggles.
`claude-switch usage [name]` would print the same figures as a table.

Both new folders sit beside `profiles/`, not inside it, so neither is ever
mistaken for a profile.

## Cases to handle

- **An older Claude Code without the report.** Fall back to reading the plain
  text that `/usage` prints.
- **No reset time yet**, because the window has not started. Show "not
  started".
- **Accounts without these limits**, such as API-key use. Show no usage line.
- **An expired login.** The probe fails; show "Log in again".

## How it would be checked

1. Reading the report: tests with a saved sample, a text-only sample, and
   nonsense.
2. One probe returns within a few seconds, writes no session history, and
   starts no MCP servers.
3. With two profiles logged in, both rows show bars.
4. Opening the panel twice within five minutes causes one probe per profile,
   not two.
5. A logged-out profile causes no probe.

## Still to decide

- Whether the fifteen-minute timer is off by default. Proposed: yes.
- Whether the menu bar figure is off by default. Proposed: yes.
- Whether to show extra-usage credits at all. Proposed: only when the account
  has them turned on.
