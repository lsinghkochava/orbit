<p align="center">
  <img src="docs/icon.png" width="128" alt="Orbit icon">
</p>

<h1 align="center">Orbit</h1>

<p align="center">
  A small, calm to-do app for macOS that keeps nudging you until things are done,<br>
  with a built-in MCP server so Claude (or any MCP client) can read and manage the same list.
</p>

<p align="center">
  <img src="docs/screenshot-dark.png" width="820" alt="Orbit in dark mode, cards layout">
</p>

## Why

Most to-do apps remind you once. Orbit's reminders *orbit back*: pick an interval and the to-do keeps returning as a notification until you tick it off. The list is also open to AI assistants through MCP, so "what's on my plate?" or "remind me every hour to review the PR" works from a chat window.

## Features

- **List or cards.** Switch layouts from the toolbar; the choice is remembered.
- **Smart lists.** Inbox, Today (due today or overdue), Upcoming (due after today), Orbiting (has a reminder) and Done, each with a live count.
- **Sorted by urgency.** Lists are split into sections, with overdue to-dos first.
- **Easy to take back.** Deleting shows an Undo button, and <kbd>⌘Z</kbd> reverses a delete or a check-off.
- **Due dates with an optional time.** Date-only by default; add a time when it matters. Overdue items turn red, today's turn amber, and the Dock badge shows how many are overdue.
- **Repeating reminders.** Every 15 min, 1 hr, 2 hr, 4 hr or any custom interval, or daily at a fixed time (say 10:00), until the to-do is done. Each notification has **Mark done** and **Stop reminding** actions.
- **Due alerts.** A one-off notification at the due time, or at 9:00 on the day for date-only to-dos.
- **Works while closed.** Reminders and alerts are scheduled with macOS, so they fire even when Orbit isn't running. Orbit opens at login by default (toggle in the Orbit menu).
- **Eleven themes**, shared with Zed Next, picked from the bottom of the sidebar: Midnight, Glacier, Cobalt, Dark, Ember, Tide, Dusk, Steel, Light, Sky, and Blue Hour, which drifts through the dark blues with the time of day.
- **Keyboard friendly.** <kbd>⌘N</kbd> focuses the add field and <kbd>Return</kbd> adds. Arrow keys move through the list, <kbd>Space</kbd> checks off, <kbd>Delete</kbd> removes, <kbd>Esc</kbd> closes the detail panel. <kbd>⌘1</kbd>–<kbd>⌘5</kbd> switch lists and <kbd>⇧⌘L</kbd> switches list and cards.
- **Accessible.** Follows Reduce Motion, Reduce Transparency and Increase Contrast.

<p align="center">
  <img src="docs/screenshot-light.png" width="820" alt="Orbit in light mode, list layout with the detail panel open">
</p>

## MCP server

`orbit-mcp` is a stdio MCP server bundled inside the app. It reads and writes the same data file as the app, so changes show up in the open window within a second, and it works whether or not Orbit is running.

Register it with Claude Code:

```sh
claude mcp add -s user orbit -- /Applications/Orbit.app/Contents/MacOS/orbit-mcp
```

Or with any client that takes a JSON config:

```json
{
  "mcpServers": {
    "orbit": { "command": "/Applications/Orbit.app/Contents/MacOS/orbit-mcp" }
  }
}
```

| Tool | What it does |
|---|---|
| `list_todos` | List `open` (default), `done` or `all` to-dos |
| `add_todo` | Add a to-do with optional `notes`, `due`, `reminder_minutes` or `reminder_time` (daily, 24h `HH:mm`) |
| `update_todo` | Change title, notes, done, due or reminder; pass `null` to clear due or reminder |
| `delete_todo` | Delete a to-do |

Ids are shown as 8-character prefixes; any unique prefix works. `due` takes `YYYY-MM-DD` for a date only, or `YYYY-MM-DDTHH:mm` / full ISO 8601 for a specific time.

Things you can then ask:

> What's overdue?
> Add "renew passport", due Friday, remind me every 2 hours.
> Mark the dentist one done.

## Download

Grab `Orbit-<version>.zip` from the [latest release](https://github.com/lsinghkochava/orbit/releases/latest), unzip it and drag **Orbit.app** into Applications. It runs on Apple silicon and Intel Macs with macOS 15 or later.

Orbit isn't notarized by Apple, so the first launch is blocked. Either right-click **Orbit.app → Open → Open**, or clear the download flag once:

```sh
xattr -dr com.apple.quarantine /Applications/Orbit.app
```

## Build from source

Orbit builds with the Swift toolchain that ships with Xcode (macOS 15+).

```sh
git clone https://github.com/lsinghkochava/orbit.git
cd orbit
ORBIT_SIGN_IDENTITY="<your signing identity>" ./scripts/bundle.sh   # builds build/Orbit.app
ditto build/Orbit.app /Applications/Orbit.app
open /Applications/Orbit.app
```

`bundle.sh` refuses to sign ad-hoc: an ad-hoc build gets a new identity on every rebuild, and macOS then keeps firing reminders the app can no longer cancel. Use any code-signing identity from `security find-identity -p codesigning` (a self-signed one is fine); it defaults to `Orbit Local Signing`.

On first launch macOS asks to allow notifications; allow them for reminders to work. Orbit also registers itself as a login item, which you can turn off under **Orbit → Open at Login** or in System Settings → General → Login Items.

## Data

Everything lives in one JSON file:

```
~/Library/Application Support/Orbit/orbit.json
```

The app and the MCP server both write it under a file lock, so neither overwrites the other's edits. Set `ORBIT_STORE_PATH` to point both at a different file.

## Development

```sh
swift test                  # core + MCP tool tests
./scripts/bundle.sh dev     # build/OrbitDev.app, separate bundle id for testing
open -n --env ORBIT_STORE_PATH=/tmp/orbit-test.json build/OrbitDev.app
```

Use the dev bundle for experiments: it has its own bundle id, so its test reminders never mix with the real app's notifications, and it never registers as a login item.

The app icon is drawn in code: `swift scripts/render-icon.swift build/icon-1024.png`.

### Layout

```
Sources/
  OrbitCore/   Todo model, JSON store with file locking, MCP tool handlers
  Orbit/       SwiftUI app: views, theme, reminder scheduling, login item
  orbit-mcp/   stdio JSON-RPC loop around OrbitCore's tools
Tests/
  OrbitCoreTests/
scripts/
  bundle.sh         build + assemble + sign the .app
  render-icon.swift renders the icon
```
