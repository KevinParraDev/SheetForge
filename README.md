<p align="center">
  <img src="docs/icon.png" width="128" alt="SheetForge icon">
</p>

<h1 align="center">SheetForge</h1>

<p align="center">
  <b>Turn animation frames into a Unity-ready sprite sheet — packed, sliced and pivoted — in one drop and one click.</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B-111?logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white" alt="Swift 5.9">
  <img src="https://img.shields.io/badge/UI-SwiftUI-0A84FF" alt="SwiftUI">
  <img src="https://img.shields.io/badge/Unity-2021.2%2B-000?logo=unity" alt="Unity 2021.2+">
  <a href="https://github.com/KevinParraDev/SheetForge/actions/workflows/build.yml"><img src="https://github.com/KevinParraDev/SheetForge/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
</p>

<p align="center"><a href="README.es.md">Leer en español</a></p>

![SheetForge workspace: animated atlas, pivot-aligned animation player and Unity export panel](docs/screenshot-workspace.png)

## Why

Artists usually export animations as numbered PNG frames. Getting them into Unity normally means packing them in a
third-party tool, importing, opening the Sprite Editor, slicing by grid, fixing every pivot by hand — and doing it all
again (often breaking animation references) every time the art changes.

SheetForge is a native macOS app that does the whole pipeline. You drop a `.zip`, a folder or a handful of images,
tweak the layout with a live preview, and save. Unity imports the PNG **already sliced into sprites with the
right pivots**, and saving again updates the sheet **without breaking** the animations and prefabs that use it.

## Features

- **Drop anything** — a `.zip`, a folder or several images (PNG, JPG, TGA, PSD, HEIC…), onto the window or the Dock icon.
- **Frame ordering** — natural sort (`frame_2` before `frame_10`), alphabetical, archive order, or manual drag-and-drop.
- **Layouts** — grid (automatic, fixed columns or fixed rows) or **MaxRects** bin packing.
- **Transparency trimming** — per frame or a shared bounding box. Pivots are recomputed against the *original* frame,
  so trimmed animations never jitter.
- **Canvas control** — fit to content up to a maximum size (optionally power of two) or a fixed size; outer margin and padding.
- **Pivots** — presets (bottom-center for characters, center, corners…) or a free pivot you drag with the mouse.
- **Live preview**
  - Atlas that re-packs with spring animations as you change settings, with zoom, hover info and click-to-inspect.
  - Animation player that aligns frames by their pivot (a jittering character means a wrong pivot), with FPS control,
    ping-pong and onion skin, plus a reorderable filmstrip.
- **Unity import settings** — Pixels Per Unit, filter mode and compression travel with the sheet.
- **One-click Unity integration** — detects the Unity project from the destination folder and installs or updates the importer.
- **Stable sprite IDs** — re-saving keeps every sprite's file ID by name, so `AnimationClip`s and prefabs keep working.
- **Pixel-exact output** — frames are copied with straight (non-premultiplied) alpha, so soft edges are not degraded.
- **Command-line interface** for scripts and batch exports.

<p align="center">
  <img src="docs/screenshot-drop.png" width="720" alt="Drop zone">
</p>

## How it works

```mermaid
flowchart LR
    A[".zip · folder · images"] --> B["FrameLoader<br/>decode to RGBA with vImage"]
    B --> C["Packer<br/>order · trim · grid / MaxRects · pivots"]
    C --> D["SheetWriter<br/>PNG + sfMd metadata chunk"]
    D -->|"saved inside Assets/"| E["Unity AssetPostprocessor<br/>SheetForgeImporter"]
    E --> F["Sprite Mode: Multiple<br/>name_0 … name_N<br/>pivots + stable IDs"]
```

1. **Decode** — every frame is decoded with Accelerate/vImage into 8-bit RGBA with straight alpha and its opaque bounds are computed.
2. **Pack** — frames are ordered, optionally trimmed and placed on a grid or with a MaxRects packer (contact-point heuristic,
   incremental pruning of free rectangles, and a search for the squarest canvas that fits).
3. **Write** — the sheet is encoded with ImageIO and a private ancillary PNG chunk (`sfMd`, with its CRC32) is injected right after
   `IHDR`. It carries a JSON description of every sprite: rect, normalized pivot, PPU, filter and compression.
   Image viewers ignore it and no sidecar files are needed.
4. **Import** — a Unity `AssetPostprocessor` reads only the first PNG chunks (it stops at `IDAT`), configures the texture importer
   and slices it through `ISpriteEditorDataProvider`. Sprite IDs are reused by name and written to the name → file ID table,
   which is what keeps references alive. If the metadata did not change, the importer leaves the texture alone, so manual
   tweaks in the Inspector are respected.

The importer ships with its own assembly definition that only compiles when the project has the **2D Sprite** package
(`versionDefines` + `defineConstraints`), so installing it can never break a project.

## Technical highlights

| Area | What it shows |
|---|---|
| **SwiftUI app architecture** | `@MainActor` observable model, background packing with structured concurrency (debounced and cancellable), custom controls, `matchedGeometryEffect`, spring animations, `Transferable` drag and drop. |
| **Algorithms** | MaxRects bin packing, automatic canvas sizing, trim-aware pivot math, natural sorting. |
| **Image processing** | Accelerate/vImage conversions, straight-alpha compositing, ImageIO encoding, hand-written PNG chunk injection and CRC32. |
| **Unity editor tooling** | `AssetPostprocessor`, `ISpriteEditorDataProvider`, `ISpriteNameFileIdDataProvider`, stable sprite file IDs, asmdef version defines. |
| **Packaging** | Swift Package Manager + a build script that assembles and signs the `.app` bundle, with an app icon drawn in Core Graphics. |
| **Tooling** | A CLI that shares the exact same code path as the app, and an offscreen `snapshot` command used to render these screenshots. |

SheetForge was built for, and is used in, the production of a 2.5D party game made in Unity 6.

## Requirements

- macOS 14 Sonoma or later
- Xcode or the Swift toolchain (Swift 5.9+) to build
- Unity 2021.2 or later with the **2D Sprite** package (tested with Unity 6)

## Build and install

```bash
git clone https://github.com/KevinParraDev/SheetForge.git
cd SheetForge
./build.sh --install    # builds build/SheetForge.app and copies it to ~/Applications
```

`./build.sh` alone only builds the app into `build/`.

## Usage

The interface is currently in Spanish; button names are shown below with their translation.

1. Open SheetForge and drop your frames (or press **⌘O**).
2. Adjust order, layout, trimming, canvas, pivot and Unity settings on the left. The atlas and the animation update live.
3. In **Exportar** (Export), choose a folder inside your Unity project's `Assets/` (it is remembered). If the project does not
   have the importer yet, press **Instalar** (Install).
4. Name the sheet and press **Guardar spritesheet** (Save, **⌘S**). Back in Unity, the texture is imported already sliced.

When the artist exports again, press **Recargar** (Reload, **⌘R**) and save again: the sheet is updated and every reference
keeps working.

| Shortcut | Action |
|---|---|
| ⌘O / ⌘R / ⌘S | Open · Reload · Save |
| ⌘P | Play / pause the animation |
| ⌘[ / ⌘] | Previous / next frame |

## Command line

The same executable works as a CLI:

```bash
SF="build/SheetForge.app/Contents/MacOS/SheetForge"

"$SF" pack walk.zip --out MyGame/Assets/Sprites --trim frame --pivot bottomCenter --ppu 100
"$SF" pack frames/ --out MyGame/Assets/Sprites --layout packed --pot
"$SF" pack f_1.png f_2.png f_3.png --out MyGame/Assets/Sprites --name jump

"$SF" install-importer MyGame              # install the Unity importer in a project
"$SF" check MyGame/Assets/Sprites          # will Unity slice sheets saved here?
"$SF" inspect MyGame/Assets/Sprites/walk.png
```

Run `SheetForge --help` for every option.

## Project structure

```
Sources/SheetForge/
├── Core/              # frame loading, packing, PNG writing, Unity project detection
├── UI/                # SwiftUI app: theme, controls, atlas, player, export panel
├── CLI.swift          # command-line interface
└── main.swift         # entry point: CLI or app
Unity/                 # the importer copied into Unity projects (C# + asmdef)
Scripts/make_icon.swift
build.sh
```

Code comments are written in Spanish.

## Roadmap

- Generate the Unity `AnimationClip` automatically
- Watch a folder and re-export on change
- Edge extrusion to avoid texture bleeding
- Metadata exporters for other engines

## License

[MIT](LICENSE) © Kevin Parra

## Author

**Kevin Parra** · Unity developer and game artist · [@KevinParraDev](https://github.com/KevinParraDev)
