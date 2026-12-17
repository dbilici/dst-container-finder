# Steam Workshop Page

## Title

Container Finder

## Description

[h1]Container Finder[/h1]

Select an item—or focus an ingredient in the crafting menu—to highlight nearby
containers that already hold that item.

[h2]How it works[/h2]

[list]
[*]Holding an item on the cursor scans for matching contents.
[*]Focusing a crafting ingredient scans for that ingredient.
[*]Clearing the cursor or crafting focus clears the highlights.
[*]The server checks real container contents; each client renders its own highlights.
[*]The requesting player receives each matching container's position and network ID, so overlapping containers are highlighted individually.
[/list]

[h2]Configuration[/h2]

[table]
[tr][th]Option[/th][th]Choices[/th][th]Default[/th][/tr]
[tr][td]Search Range[/td][td]10 / 20 / 30 / 40 world units[/td][td]20 world units[/td][/tr]
[tr][td]Storage Containers[/td][td]Enabled / Disabled[/td][td]Enabled[/td][/tr]
[tr][td]Cooking Stations[/td][td]Enabled / Disabled[/td][td]Disabled[/td][/tr]
[tr][td]Dropped Backpacks[/td][td]Enabled / Disabled[/td][td]Disabled[/td][/tr]
[tr][td]Drying Racks[/td][td]Enabled / Disabled[/td][td]Disabled[/td][/tr]
[tr][td]Debug Mode[/td][td]Off / Log / Chat + Log[/td][td]Off[/td][/tr]
[/table]

[h2]Multiplayer[/h2]

The server performs the scan and the requesting client displays the result.
The server and every joining player must install and enable the same version.
Normal mode does not write diagnostic chat. [b]Chat + Log[/b] can broadcast
technical item/position lines, so use it only briefly in a private test world.

[h2]Troubleshooting[/h2]

Use [b]Log[/b] for quiet diagnostics or [b]Chat + Log[/b] during a short live
test. Run [code]CONTAINER_FINDER_DEBUG()[/code] in the console to print the
current range, target filters, runtime side, and active highlight count.

Version: 1.6.7

Source code and bug reports:
https://github.com/dbilici/dst-container-finder
