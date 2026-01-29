# PROJECT KNOWLEDGE BASE: FIRSTPERSON

**Generated:** 2026-01-29
**Commit:** 1834fa6
**Branch:** master

## OVERVIEW
Godot 4.5 First-Person Movement Prototype focused on advanced physics (bunnyhopping, air-strafing, wall-running). Built as a tuning lab for playtest feedback.

## STRUCTURE
```
.
├── Scripts/            # Core GDScript logic (Physics, Managers, UI)
├── Scenes/             # Godot scenes (.tscn)
├── addons/             # Plugins (DebugDraw3D, NvimBridge)
├── examples_dd3d/      # DebugDraw3D demo scenes (non-production)
├── PrototypeTextures/  # Color-coded placeholder textures
├── fbx/                # 3D Character models & animations
├── Sounds/             # Audio assets (Freesound.org source)
└── .sisyphus/          # Agentic planning and refactor docs
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Movement Physics | `Scripts/fps_controller.gd` | 625-line core; Quake-style acceleration logic |
| Level Generation | `Scripts/BhopGym.gd` | @tool script; procedural platform generation |
| Physics Tuning UI| `Scripts/PhysicsTweaker.gd` | Runtime editor for movement parameters |
| Data Logging | `Scripts/MetricsLogger.gd` | Threaded CSV logging of player movement |
| Input Mapping | `project.godot` | WASD + Gamepad analog look/move (0.2 deadzone) |
| Tuning Guide | `PHYSICS_GUIDE.md` | Recipes and parameter descriptions |

## CODE MAP (TOP SYMBOLS)
| Symbol | Type | Location | Role |
|--------|------|----------|------|
| `BhopGym` | class_name | `Scripts/BhopGym.gd` | Procedural gym orchestrator |
| `MetricsLogger` | class_name | `Scripts/MetricsLogger.gd` | Threaded data collector |
| `ReplayManager` | class_name | `Scripts/ReplayManager.gd` | CSV replay playback engine |
| `FpsController` | Scene Root | `Scenes/FPSController.tscn` | Central player component |
| `DebugDraw3D` | Global API | `addons/debug_draw_3d/` | External debug visualization |

## CONVENTIONS
- **Strict Typing**: ALL GDScript must have explicit type hints (`var x: float`, `func y() -> void`).
- **Guard Clauses**: Max 2 levels of indentation. Use early returns/continues to flatten logic.
- **Private Prefix**: Internal variables/methods MUST start with `_`.
- **Documentation**: Use `##` for class/function docs. Include `@tutorial` links for math logic.
- **Node Refs**: Use `@onready var name: Type = $NodePath`.

## ANTI-PATTERNS (THIS PROJECT)
- **Deep Nesting**: DO NOT use nested if/else chains > 2 levels.
- **Asset Polluting**: NEVER put audio/models in `Scripts/`. Audio → `Sounds/`, Models → `fbx/`.
- **Momentum Killing**: DO NOT clamp velocity directly during state transitions; use `maxf(current, minimum)` to preserve speed.
- **Missing Tool Guards**: ALWAYS use `if Engine.is_editor_hint():` in `@tool` scripts for runtime-only logic.

## COMMANDS
```bash
# Run project
godot project.godot

# Open in Editor
godot --editor project.godot

# Export Windows Build
godot --headless --export-release "Windows Desktop" ./FirstPerson.exe
```

## NOTES
- **Audio Polyphony**: Uses a manual pool of 8 players (`fps_controller.gd`) due to engine limitations.
- **Physics Tuning**: Physics configs save to `user://physics_config.csv`.
- **Asset Duplication**: Note that some sounds currently exist in both `Scripts/` and `Sounds/` (Cleanup pending).
