# HackSlashDemo (Godot 4 — Hi-Bit Dark Samurai)

A 2D side-scrolling Hack & Slash combat prototype built in **Godot 4** featuring a custom **Hi-Bit (~75 px)** Dark Gothic Samurai character, pixel-accurate dynamic hitboxes, separated Slash VFX layer, and Sekiro-inspired Guard/Deflect mechanics.

## Highlights
- **Hi-Bit Pixel Art Pipeline:** Unified 28-color palette, 1 px dark outline, locked `CELL_H = 104` / `FOOT_Y = 98` multi-atlas setup with zero vertical pop across all states.
- **Pixel-Perfect Rendering:** `640×360` viewport (`1280×720` window) with `Nearest` filtering, `snap_2d_transforms_to_pixel`, `snap_2d_vertices_to_pixel`, and HDR 2D Bloom (`WorldEnvironment`).
- **Dual 4-Hit Combat Stances:**
  - `[1] WIDE LUNGE`: Wide 45° forward lunges with **separated Body + SlashVFX layers** (recolorable HDR elements or toggle VFX off).
  - `[2] KLING CLEAN`: Bare-steel 4-hit combo with 0% baked VFX.
- **Visual–Hitbox Honesty:** Dynamic per-hit `RectangleShape2D` hitboxes measured directly from active sprite pixels (+4–5 px generosity).
- **Sekiro Guard & Deflect:** `guard_enter` → `guard_hold` → `guard_exit` with a `0.22s` perfect deflect window (`parry_deflect`), HDR spark burst, hitstop, camera shake, and early counter-attack cancel.

## Controls
| Key / Input | Action |
| :--- | :--- |
| `A` / `D` or `←` / `→` | Run |
| `Space` / `W` / `↑` | Jump (variable jump height + coyote time + jump buffer) |
| `J` / `Z` / `Left Click` | 4-Hit Melee Combo (input buffered) |
| `L` / `Right Click` | Sekiro Guard (opens `0.22s` Perfect Deflect window) |
| `H` | Simulate incoming enemy hit (test Deflect / Block / Hurt) |
| `K` / `Shift` | Dash (with afterimage ghosts & attack-cancel) |
| `Q` / `Tab` | Switch Stance (`[1] WIDE LUNGE` ↔ `[2] KLING CLEAN`) |
| `E` | Cycle Slash VFX Color (`SILVER`, `EMERALD`, `CRIMSON`, `VIOLET`, `GOLD`, `OFF`) |

## Project Structure
```text
HackSlashDemo/
├── project.godot
├── scenes/
│   └── main.tscn
├── scripts/
│   ├── player.gd
│   ├── dummy_enemy.gd
│   └── camera_shake.gd
└── assets/sprites/
    ├── dark-samurai.tres            # Unified SpriteFrames (19 animations)
    ├── dark-samurai-lunge-vfx.tres  # Separated SlashVFX SpriteFrames
    └── dark-samurai*.png            # Hi-Bit atlases
```

## Running the Project
1. Open **Godot 4.3+** (tested on Godot 4.7.2).
2. Import `project.godot` and press **F5**.
