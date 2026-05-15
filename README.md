# Claude Notifier

Native Windows toast notifications with token usage and plan limits after every Claude Code response.

![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?logo=windows)
![Claude Code](https://img.shields.io/badge/Claude-Code-D97706)
![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?logo=python)

---

## What it does

After every Claude Code response, a notification pops up automatically showing:

- **Turn tokens** — input, output and total
- **Current session (5h)** — % of limit used with a progress bar and time until reset
- **Weekly (7d)** — % of weekly limit used with a progress bar and time until reset

A system tray icon lets you pause or resume notifications at any time with a single click.

---

## Installation

### Option 1 — Executable (recommended)

1. Download `Claude Notifier.exe` from the [Releases page](../../releases/latest)
2. Run the `.exe`
3. Done — the icon appears in the system tray and notifications are active

On first launch the app automatically configures the Claude Code hook and copies the required files to `%APPDATA%\Claude Notifier\`. No terminal needed.

### Option 2 — From source

**Requirements:** Python 3.10+, Claude Code installed and signed in

```bash
git clone https://github.com/your-username/notyclaude
cd notyclaude
pip install pystray pillow
python tray.py
```

To build the `.exe` yourself:

```bash
pip install pyinstaller
build.bat
# Output: dist/Claude Notifier.exe
```

---

## Usage

| Action | Result |
|---|---|
| Double-click the `.exe` | Purple icon appears in the system tray |
| Right-click → Pause | Notifications stop, icon turns gray |
| Right-click → Resume | Notifications resume, icon turns purple |
| Right-click → Start with Windows | Toggles launch at startup |
| Right-click → Open usage log | Opens `token-usage.log` |
| Right-click → Exit | Removes the tray icon |

---

## How it works

```
Claude Code finishes a response
              │
              ▼
  "Stop" hook fires notify-tokens.ps1
              │
              ├── Reads local session transcript → turn token counts
              ├── Calls Anthropic API → session (5h) and weekly (7d) utilization
              └── Sends native Windows 11 toast notification
```

The tray app (`tray.py`) controls a flag file at `%APPDATA%\Claude Notifier\.paused`. The notification script checks that flag on every run and exits silently when paused.

### Data sources

| Field | Source |
|---|---|
| Input / output tokens | Claude Code local session transcript (JSONL) |
| Cache read tokens | Claude Code local session transcript (JSONL) |
| Session % (5h) | `anthropic-ratelimit-unified-5h-utilization` response header |
| Weekly % (7d) | `anthropic-ratelimit-unified-7d-utilization` response header |
| Reset time | `*-reset` headers (Unix timestamp) converted to local time |

---

## File layout

```
notyclaude/
├── tray.py               # System tray app
├── notify-tokens.ps1     # PowerShell hook script — bundled inside the .exe
├── build.bat             # Compiles the .exe with PyInstaller
└── README.md

%APPDATA%\Claude Notifier\   ← created automatically on first run
├── notify-tokens.ps1         # Script extracted from the .exe
├── token-usage.log           # Usage history
└── .paused                   # Pause flag (absent = active)
```

---

## Requirements

- Windows 10 / 11
- [Claude Code](https://claude.ai/code) installed and signed in
- Claude Pro plan or above (required for the rate-limit response headers)

---

## Uninstall

1. Right-click the tray icon → **Exit**
2. Delete the `.exe`
3. Delete the folder `%APPDATA%\Claude Notifier`
4. Remove the `Stop` hook entry from `~/.claude/settings.json` manually, or simply run the app once more and then delete it — the hook points to a path that no longer exists and will be ignored
# ClaudeFy
Native Windows toast notifications showing token usage and plan limits after every Claude Code response.
