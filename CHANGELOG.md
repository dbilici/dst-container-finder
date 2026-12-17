# Changelog

## 1.6.7 - Exact container highlights

- Match server results by network ID to avoid highlighting overlapping containers that lack the requested item.
- Label search ranges in world units. The radii remain 10, 20, 30, and 40.
- Add regression coverage for overlapping containers and delayed highlight responses.

## 1.6.6 - Highlight request stabilization

- Track the actual focused ingredient widget instead of reacting to unrelated
  focus-loss events.
- Deduplicate repeated highlight requests for the same prefab.
- Tag each request with an ID and reject delayed replies from older requests,
  including rapid drop-and-pick-up transitions for the same item.

## 1.6.5 - Active item highlight restoration

- Restore the held active item's container highlights after crafting ingredient
  focus ends or the crafting tab closes.
- Keep the 1.6.4 ingredient-hover cleanup and delayed-response protection.

## 1.6.4 - Crafting ingredient highlight cleanup

- Clear container highlights when the cursor leaves a crafting ingredient.
- Ignore delayed server highlight responses after ingredient focus has ended.

## 1.6.3 - Diagnostics and Workshop copy

- Added the `CONTAINER_FINDER_DEBUG()` console status command.
- Expanded the Workshop description with triggers, target types, defaults, and
  multiplayer requirements.

## 1.6.2 - Dropped backpack option

- Added a `Dropped Backpacks` option.
- Added Steam Workshop ID and URL metadata.
- Kept dropped backpacks disabled by default.
- Separated backpack-like portable containers from regular storage containers.

## 1.6.1 - Search target options

- Added configurable search range.
- Added options for storage containers, cooking stations, and drying racks.
- Default behavior now focuses on regular storage containers.
- Kept cooking stations and drying racks available as opt-in target categories.

## 1.6.0 - Repository standardization

- Renamed the Steam-visible mod title to `Container Finder`.
- Updated Steam-visible author metadata to `k0za1ak`.
- Cleaned local duplicate files from the repository package.
- Added repository documentation and Workshop page copy.
- Preserved the multiplayer-safe container position highlight flow.
- Updated the debug startup version line.

## 1.5.7 - Debug mode update

- Added optional debug modes: Off, Log, and Chat + Log.
- Kept server-side container scanning and client-side highlighting.
