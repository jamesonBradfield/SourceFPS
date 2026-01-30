# PROJECT KNOWLEDGE BASE: FIRSTPERSON

**Generated:** 2026-01-30
**Branch:** master

## OVERVIEW
Godot 4.5 First-Person Movement Prototype focused on advanced physics (bunnyhopping, air-strafing, wall-running). Built as a tuning lab for playtest feedback.

## STRUCTURE
```
.
├── Scripts/
│   ├── Player/              # Player-specific components
│   │   ├── fps_controller.gd      # Core physics (Quake-style)
│   │   ├── camera_controller.gd   # FOV, pitch, roll effects
│   │   ├── audio_manager.gd       # Polyphonic audio pool
│   │   └── Resources/
│   │       ├── movement_config.gd     # MovementConfig class
│   │       ├── player_audio_config.gd # PlayerAudioConfig class
│   │       ├── default_movement.tres  # Default physics preset
│   │       └── default_audio.tres     # Default audio preset
│   ├── Runtime/             # Level & gameplay elements
│   │   ├── BhopGym.gd            # Procedural gym generator
│   │   ├── BoostPad.gd           # Speed boost trigger
│   │   ├── MovingPlatform.gd     # Oscillating platform
│   │   └── PlayerResetZone.gd    # Death/reset trigger
│   ├── Logging/             # Data & feedback systems
│   │   ├── MetricsLogger.gd      # Threaded CSV logging
│   │   ├── ReplayManager.gd      # Ghost playback engine
│   │   └── NieceRandomizer.gd    # Feedback auto-tuner
│   └── UI/
│       └── PhysicsTweaker.gd     # Runtime parameter editor
├── Scenes/             # Godot scenes (.tscn)
├── addons/             # Plugins (DebugDraw3D, NvimBridge)
├── PrototypeTextures/  # Color-coded placeholder textures
├── fbx/                # 3D Character models & animations
└── Sounds/             # Audio assets (Freesound.org source)
```

## WHERE TO LOOK
| Task | Location | Notes |
|------|----------|-------|
| Movement Physics | `Scripts/Player/fps_controller.gd` | Slimmed core; delegates to components |
| Physics Config | `Scripts/Player/Resources/movement_config.gd` | Swappable Resource for tuning |
| Camera Effects | `Scripts/Player/camera_controller.gd` | FOV, roll, sensitivity |
| Audio Playback | `Scripts/Player/audio_manager.gd` | 8-player pool with pitch variance |
| Level Generation | `Scripts/Runtime/BhopGym.gd` | @tool script; procedural platforms |
| Physics Tuning UI | `Scripts/UI/PhysicsTweaker.gd` | Runtime editor |
| Data Logging | `Scripts/Logging/MetricsLogger.gd` | Threaded CSV logging |
| Input Mapping | `project.godot` | WASD + Gamepad (0.2 deadzone) |

## CODE MAP (TOP SYMBOLS)
| Symbol | Type | Location | Role |
|--------|------|----------|------|
| `MovementConfig` | Resource | `Scripts/Player/Resources/` | Swappable physics preset |
| `PlayerAudioConfig` | Resource | `Scripts/Player/Resources/` | Swappable audio preset |
| `CameraController` | class_name | `Scripts/Player/` | Camera effects handler |
| `PlayerAudioManager` | class_name | `Scripts/Player/` | Audio pool manager |
| `BhopGym` | class_name | `Scripts/Runtime/` | Procedural gym orchestrator |
| `MetricsLogger` | class_name | `Scripts/Logging/` | Threaded data collector |
| `ReplayManager` | class_name | `Scripts/Logging/` | CSV replay playback |

## CONVENTIONS
- **Strict Typing**: ALL GDScript must have explicit type hints (`var x: float`, `func y() -> void`).
- **Guard Clauses**: Max 2 levels of indentation. Use early returns/continues to flatten logic.
- **Private Prefix**: Internal variables/methods MUST start with `_`.
- **Documentation**: Use `##` for class/function docs.
- **Node Refs**: Use `@onready var name: Type = $NodePath`.
- **Resources over Exports**: Use Resource classes for swappable configs, not inline @export vars.
- **Component Delegation**: fps_controller delegates to camera_controller and audio_manager.

## ANTI-PATTERNS (THIS PROJECT)
- **Deep Nesting**: DO NOT use nested if/else chains > 2 levels.
- **Asset Polluting**: NEVER put audio/models in `Scripts/`. Audio → `Sounds/`, Models → `fbx/`.
- **Momentum Killing**: DO NOT clamp velocity directly during state transitions; use `maxf(current, minimum)`.
- **Missing Tool Guards**: ALWAYS use `if Engine.is_editor_hint():` in `@tool` scripts.
- **Hardcoded Config**: Use Resource exports, not inline values.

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
- **Audio Polyphony**: Uses PlayerAudioManager with 8-player pool.
- **Physics Tuning**: Configs are now Resources; UI saves to `user://physics_config.csv`.
- **Preset Swapping**: Swap MovementConfig resources for different "feel" presets (Quake, Titanfall, etc.).
