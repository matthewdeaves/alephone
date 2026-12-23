# Marathon for old Macs

![Marathon in play](docs/images/readme/marathon-5.jpg)

All three of Bungie's Marathon games for PowerPC, Intel and Apple Silicon Macs, from Mac OS X 10.3.9 Panther to today's macOS. It is a fork of [Aleph One](https://github.com/Aleph-One-Marathon/alephone), the open-source Marathon engine.

Marathon, Marathon 2 and Marathon Infinity are all in the download, so there is nothing else to find.

## Download

**[Get the latest release](https://github.com/matthewdeaves/alephone/releases/latest)** and pick `AlephOne-<version>-Classic-Mac.dmg`.

The one disk image works on every Mac listed below. It is signed and notarised by Apple, so it opens normally on new Macs too.

## Which Macs

| Mac | System |
|---|---|
| PowerPC G3, G4 and G5 | Mac OS X 10.3.9 or later |
| 32-bit Intel (Core Solo, Core Duo) | Mac OS X 10.4.4 or later |
| 64-bit Intel | Mac OS X 10.6 or later |
| Apple Silicon (M1 and later) | macOS 11 or later |

Early Intel Macs with GMA 950 graphics run it slowly. What has been tested on real Macs is in [docs/SUPPORT.md](docs/SUPPORT.md).

## Install

1. Open the disk image and drag the whole `Aleph One` folder to Applications.
2. Open `Aleph One.app` in that folder and choose a game. Each one keeps its own saves and settings.

## Screenshots

<table>
<tr>
<td width="50%"><img src="docs/images/readme/marathon-1.jpg" alt="Trouble at the door"><br>Trouble at the door</td>
<td width="50%"><img src="docs/images/readme/marathon-6.jpg" alt="Friendly crew"><br>Friendly crew</td>
</tr>
<tr>
<td width="50%"><img src="docs/images/readme/marathon-4.jpg" alt="Two of them in the next room"><br>Two of them in the next room</td>
<td width="50%"><img src="docs/images/readme/marathon-3.jpg" alt="Picking up ammunition"><br>Picking up ammunition</td>
</tr>
<tr>
<td width="50%"><img src="docs/images/readme/marathon-2.jpg" alt="Looking for the way out"><br>Looking for the way out</td>
<td width="50%"><img src="docs/images/readme/marathon-9.jpg" alt="Down the corridor"><br>Down the corridor</td>
</tr>
<tr>
<td width="50%"><img src="docs/images/readme/marathon-7.jpg" alt="Supplies on the floor"><br>Supplies on the floor</td>
<td width="50%"><img src="docs/images/readme/chooser.jpg" alt="Choosing a game"><br>Choosing a game</td>
</tr>
</table>

## Controls

| Action | Keys |
|---|---|
| Move and sidestep | W A S D |
| Look | Mouse or the arrow keys |
| Fire, second trigger | Left and right mouse buttons |
| Change weapon | F and R, mouse wheel |
| Open doors, use switches | Tab |
| Map | M |
| Run, swim | Left Ctrl |
| Full screen or window | Cmd-Return |
| Menu | Esc |

Marathon has no jump or crouch. The full list is in [docs/CONTROLS.md](docs/CONTROLS.md).

The game starts full screen at your desktop's resolution.

## Running a server

There is a Linux server for network games: see [SERVER.md](SERVER.md).

## Building it yourself

Clone with `--recurse-submodules` to get the game data. The old-Mac build is described in [PORTING-PPC.md](PORTING-PPC.md), [docs/BUILD-OPERATIONS.md](docs/BUILD-OPERATIONS.md), [BUILD-HOST.md](BUILD-HOST.md) and [docs/RELEASE.md](docs/RELEASE.md). For Linux, Windows and current macOS alone, follow [Aleph One's own instructions](https://github.com/Aleph-One-Marathon/alephone#readme). Fixes made for old Macs are listed in [BUGFIXES.md](BUGFIXES.md).

## Licence and credits

[GPL v3](COPYING), the same as Aleph One. Thanks to the [Aleph One developers](https://github.com/Aleph-One-Marathon/alephone), and to Bungie for releasing the Marathon games for free.

## More games for old Macs

[Quake](https://github.com/matthewdeaves/old-mac-quakespasm), [Quake II](https://github.com/matthewdeaves/old-mac-quake2), [Quake III Arena](https://github.com/matthewdeaves/old-mac-quake3), [Half-Life](https://github.com/matthewdeaves/old-mac-half-life-1)
