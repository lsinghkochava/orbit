# Orbit

A small macOS to-do app in the skwad-next look, with an MCP server so Claude can read and edit the same to-dos.

- To-dos in a list or as cards; Inbox, Today, Upcoming, Orbiting (has a reminder) and Done.
- One due date per to-do, date only or with a time.
- Repeating reminders every 15 min, 1 hr, 2 hr, 4 hr or a custom interval, until the to-do is done. They are system notifications, so they fire while Orbit is closed; each has Mark done and Stop reminding actions.

## Build

```sh
swift test
./scripts/bundle.sh          # build/Orbit.app, ad-hoc signed
```

## Data

`~/Library/Application Support/Orbit/orbit.json`, shared by the app and `orbit-mcp` under a file lock. `ORBIT_STORE_PATH` points both at another file.

## MCP

`orbit-mcp` (stdio) ships inside the bundle:

```sh
claude mcp add -s user orbit -- /Applications/Orbit.app/Contents/MacOS/orbit-mcp
```

Tools: `list_todos`, `add_todo`, `update_todo`, `delete_todo`. Ids are 8-character prefixes; any unique prefix works.
