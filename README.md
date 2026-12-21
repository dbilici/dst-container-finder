# Container Finder

Public Don't Starve Together mod that highlights nearby containers containing the selected item.

![Container Finder](workshop_preview.png)

## Status

- Steam Workshop visibility: Public
- Workshop ID: `3750923688`
- Workshop URL: https://steamcommunity.com/sharedfiles/filedetails/?id=3750923688
- Steam title: `Container Finder`
- Local source package: `Chest_Finder`
- Mod name: `Container Finder`
- Author: `k0za1ak`
- Source repository: https://github.com/dbilici/dst-container-finder
- Repository folder: `dst-container-finder`
- Source version: `1.6.7`
- Published Workshop version: `1.6.6`

## Features

- Highlights nearby storage containers that contain the selected item.
- Uses a server-side scan so real container contents are checked by the host/server.
- Sends matching containers' positions and network IDs to the requesting player for precise highlights.
- Supports ingredient UI focus and active item changes.
- Adds configurable search range.
- Lets players include or exclude storage containers, cooking stations, dropped backpacks, and drying racks.
- Includes optional debug modes for log or chat + log diagnostics.

## Configuration

| Option | Values | Default |
| --- | --- | --- |
| Search Range | Short (10), Normal (20), Wide (30), Very Wide (40) world units | Normal (20 world units) |
| Storage Containers | Enabled, Disabled | Enabled |
| Cooking Stations | Disabled, Enabled | Disabled |
| Dropped Backpacks | Disabled, Enabled | Disabled |
| Drying Racks | Disabled, Enabled | Disabled |
| Debug Mode | Off, Log, Chat + Log | Off |

## Diagnostics

`Log` writes detailed scan/RPC/highlight activity to the client and server
logs. `Chat + Log` also surfaces shortened lines in game while testing. The
following console command prints a one-line status even when Debug Mode is off:

```text
CONTAINER_FINDER_DEBUG()
```

## Install Locally

Copy this folder into the Don't Starve Together mods folder, then enable it from the in-game mod screen.

Common macOS location:

```text
~/Library/Application Support/Steam/steamapps/common/Don't Starve Together/dontstarve_steam.app/Contents/mods/
```

## Repository Notes

- Keep generated or OS-local files out of Git (`.DS_Store`, logs, temporary zips).
- Keep Workshop metadata in this README.
- Keep the Steam Workshop page text in `STEAM_WORKSHOP.md`.
- Tag GitHub releases when publishing Workshop updates.
