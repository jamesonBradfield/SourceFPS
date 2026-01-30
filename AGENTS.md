# PROJECT KNOWLEDGE BASE: FIRSTPERSON

**Generated:** 2026-01-30
**Branch:** master

## OVERVIEW
Godot 4.5 First-Person Movement Prototype focused on advanced physics (bunnyhopping, air-strafing, wall-running). Built as a tuning lab for playtest feedback.

## STRUCTURE
```
.
├── Scripts/             # Hierarchical logic (see sub-AGENTS.md)
│   ├── Player/          # Core physics & camera
│   ├── Runtime/         # Level generation & hazards
│   ├── Logging/         # Metrics & Replays
│   └── UI/              # Runtime tuning
├── Scenes/              # Godot scenes (.tscn)
├── addons/              # Plugins (DebugDraw3D, NvimBridge)
├── PrototypeTextures/   # Placeholder assets
├── fbx/                 # 3D models
└── Sounds/              # Audio assets
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Movement Physics | `Scripts/Player/` | See `Scripts/Player/AGENTS.md` |
| Level Generation | `Scripts/Runtime/` | See `Scripts/Runtime/AGENTS.md` |
| Data Logging | `Scripts/Logging/` | See `Scripts/Logging/AGENTS.md` |
| Physics Tuning UI | `Scripts/UI/PhysicsTweaker.gd` | Runtime editor |
| Input Mapping | `project.godot` | WASD + Gamepad (0.2 deadzone) |

## CONVENTIONS
- **Strict Typing**: ALL GDScript must have explicit type hints (`var x: float`, `func y() -> void`).
- **Guard Clauses**: Max 2 levels of indentation. Use early returns to flatten logic.
- **Private Prefix**: Internal variables/methods MUST start with `_`.
- **Node Refs**: Use `@onready var name: Type = $NodePath`.
- **Resources over Exports**: Use Resource classes for configs, not inline @export vars.

## ANTI-PATTERNS
- **Deep Nesting**: DO NOT use nested if/else chains > 2 levels.
- **Asset Polluting**: NEVER put audio/models in `Scripts/`. Audio → `Sounds/`, Models → `fbx/`.
- **Momentum Killing**: DO NOT clamp velocity directly; use `maxf(current, minimum)`.
- **Missing Tool Guards**: ALWAYS use `if Engine.is_editor_hint():` in `@tool` scripts.

## COMMANDS
```bash
# Run project
godot project.godot

# Open in Editor
godot --editor project.godot

# Export Windows Build
godot --headless --export-release "Windows Desktop" ./FirstPerson.exe
```
