## Install

1. Download the `.dmg` file below, open it, and drag **ClaudeSwitch** onto **Applications**.
2. Open ClaudeSwitch from Applications. macOS says it could not verify the app, because this build is not notarized by Apple. Click **Done**.
3. Open **System Settings › Privacy & Security**, scroll down to the message about ClaudeSwitch, and click **Open Anyway**.
4. Click the new icon in the menu bar, then **Setup needed**, then **Install**.

Step 3 is needed once for each version. This command does the same from a terminal:

```sh
xattr -dr com.apple.quarantine /Applications/ClaudeSwitch.app
```

Needs macOS 14 or newer and [Claude Code](https://code.claude.com). To check the download, put both files in one folder and run `shasum -a 256 -c ClaudeSwitch-*.dmg.sha256`.

