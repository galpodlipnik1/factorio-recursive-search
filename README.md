# Recursive Blueprint Finder

A [Factorio](https://www.factorio.com/) mod (v2.1+) that adds a recursive search UI for your blueprint libraries, letting you instantly find any blueprint or book by name, description, tag, or entity count across all nested books.

## Features

- **Full-text search** across all blueprints and books, including deeply nested ones — searches name, description, breadcrumb path, and tags
- **Blueprint icons** displayed per result, resolved from the blueprint's custom icon data
- **Entity count** shown inline for each blueprint (e.g. `Iron Smelter (128)`)
- **Browse mode** — click any book result to drill into its direct children
- **Auto-focus** — the search field is focused the moment you open the window, no click needed
- **Tag search** — blueprints with blueprint tags are indexed and searchable by tag key or value
- **Whole library** — indexes your own and the shared game blueprints, including ones not yet transferred into the save
- **Fresh index** — rebuilds each time you open the window, or on manual refresh
- **Paged results** — shows 50 results at a time, with a **Show more** button for the rest
- **Status bar** showing entry count, match count, index state, and last rebuild tick
- Keyboard-friendly: `Enter` pastes the first result, `Esc` closes the window

## Usage

| Action                   | Binding                                                  |
| ------------------------ | -------------------------------------------------------- |
| Toggle the search window | `Ctrl + Shift + F` (configurable in Settings → Controls) |
| Shortcut bar button      | Click **Recursive Blueprint Finder**                     |

- Type at least 2 characters to start searching.
- Results show the blueprint icon, name, entity count, type tag, and full breadcrumb path.
- Click a **blueprint** result to paste it into your cursor.
- Click a **book** result to browse its contents.
- Use the **Back** button to navigate up the book hierarchy.
- Click **Refresh** (↻) in the title bar to force a full index rebuild.

## Installation

### From the Factorio Mod Portal

Search for **Recursive Blueprint Finder** in the in-game mod browser or on the [Factorio Mod Portal](https://mods.factorio.com/).

### Manual

1. Download or clone this repository.
2. Copy the folder into your Factorio `mods/` directory.
3. Launch Factorio and enable the mod.

## Requirements

- Factorio **2.1** or newer
- Base mod **≥ 2.1.0**

## Project Structure

```
control.lua              ← mod entry point, registers all event handlers
data.lua                 ← hotkey and shortcut definitions
scripts/
├── events.lua           ← event wiring and orchestration
├── index/
│   ├── indexer.lua      ← incremental rebuild + label/icon warmup pipeline
│   ├── search.lua       ← ranked full-text query and browse-mode filter
│   └── state.lua        ← per-player state stored in storage
├── ui/
│   └── ui.lua           ← GUI construction and refresh
└── lib/
    ├── logger.lua        ← structured key=value log helper
    ├── placement.lua     ← exports a record and pastes it into the player cursor
    ├── resolver.lua      ← resolves a slot-path to a blueprint record
    └── util.lua          ← normalization, search text, sprite paths, misc helpers
```

## How Indexing Works

On open (or manual refresh), the mod walks your own library and the shared game blueprints at 100 records per tick, reading each record's name, description, icon, breadcrumb path, entity count, and tags.

Records whose contents the game has not transferred into the save yet are *previews*. They are still listed with their name and icon, but have no entity count. Clicking one opens it in the game's blueprint window, which makes the game transfer it, and the mod then pastes it. Close that window to cancel.

If a name or icon can't be read directly, a slower warmup decodes the blueprint string into a temporary item stack (1 entry per tick), prioritizing visible results. Rows update in place.

## Version

**0.1.7**

## License

This project is licensed under the [MIT License](LICENSE).
