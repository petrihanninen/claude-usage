# Claude Usage

A tiny macOS menu bar app that shows your Claude rate-limit usage. The menu bar
shows the Claude spark with your current session percentage; clicking it opens
a menu with every limit (session, weekly all-models, weekly per-model) as a
progress bar with its reset time.

## How it works

The app reads the Claude Code OAuth token from the macOS Keychain (the
`Claude Code-credentials` item, via `/usr/bin/security`, falling back to
`~/.claude/.credentials.json`) and polls Anthropic's OAuth usage endpoint
(`https://api.anthropic.com/api/oauth/usage`) every 60 seconds, on wake from
sleep, and whenever the menu is opened. This is the same data the `/usage`
command shows inside Claude Code.

The app never refreshes the token itself (that could desync Claude Code's
stored refresh token). If the token has expired, the menu says so — opening
Claude Code once refreshes it, and the app picks up the new token on its next
poll.

## Build & install

Requires Xcode command line tools (Swift 5.9+, macOS 13+).

```sh
make check      # build and print current usage to the terminal
make run        # build the .app bundle and launch it from dist/
make install    # copy to /Applications and launch
```

To have it start automatically, use the **Launch at Login** toggle in the
menu, or from the command line (the app must be in /Applications first):

```sh
/Applications/ClaudeUsage.app/Contents/MacOS/ClaudeUsage --enable-login
/Applications/ClaudeUsage.app/Contents/MacOS/ClaudeUsage --disable-login
```

The bundle is ad-hoc signed (`codesign --sign -`), which is fine for a
locally built personal app.

## Menu

- One row per limit: name, percentage, color-coded progress bar
  (green → orange at 70% → red at 90%, or earlier if the API reports a
  warning/exceeded severity), and the reset time.
- Refresh Now, Open Usage on claude.ai, Launch at Login, Quit.
