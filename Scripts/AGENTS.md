# SCRIPTS KNOWLEDGE BASE

## OVERVIEW
Core logic for movement physics, procedural level generation, metrics collection, and runtime tuning.
Organized into domain-specific subfolders with Resource-based configuration.

## STRUCTURE
```
Scripts/
├── Player/                   # Player-specific components
│   ├── fps_controller.gd     # Core physics (Quake-style acceleration)
│   ├── camera_controller.gd  # FOV, pitch, roll effects
│   ├── audio_manager.gd      # Polyphonic audio pool
│   └── Resources/
│       ├── movement_config.gd    # MovementConfig Resource class
│       └── player_audio_config.gd # PlayerAudioConfig Resource class
│
├── Runtime/                  # Level & gameplay elements
│   ├── BhopGym.gd           # Procedural gym generator (@tool)
│   ├── BoostPad.gd          # Speed boost Area3D
│   ├── MovingPlatform.gd    # Oscillating platform
│   └── PlayerResetZone.gd   # Death/reset trigger
│
├── Logging/                  # Data & feedback systems
│   ├── MetricsLogger.gd     # Threaded CSV logging
│   ├── ReplayManager.gd     # Ghost playback engine
│   └── NieceRandomizer.gd   # Feedback-based auto-tuner
│
└── UI/
    └── PhysicsTweaker.gd    # Runtime parameter editor
```

## WHERE TO LOOK
| Task | Location |
|------|----------|
| Physics Tuning | `Player/fps_controller.gd` or `Player/Resources/movement_config.gd` |
| Camera Effects | `Player/camera_controller.gd` |
| Audio Playback | `Player/audio_manager.gd` + `Player/Resources/player_audio_config.gd` |
| Procedural Levels | `Runtime/BhopGym.gd` |
| Data Pipeline | `Logging/MetricsLogger.gd`, `Logging/ReplayManager.gd` |
| Runtime UI | `UI/PhysicsTweaker.gd` |

## RESOURCES
Resources enable swappable configurations without code changes:
- **MovementConfig**: Ground/air/wall physics parameters. Swap presets like "Quake" vs "Titanfall".
- **PlayerAudioConfig**: Sound assets + timing. Swap surface-specific audio packs.

## CONVENTIONS
- **Signal Naming**: Past-tense for events (`landed`, `jumped`, `successful_bhop`).
- **State Machines**: `enum State` + `match` for physics branching.
- **Parameter Grouping**: `@export_group` for inspector organization.
- **Dynamic Loading**: `load("res://Scripts/Runtime/...")` for obstacle scripts.
- **Component Delegation**: fps_controller delegates to camera_controller and audio_manager.

## ANTI-PATTERNS
- **Momentum Clamping**: NEVER set `velocity` directly during transitions; use `maxf(current, target)`.
- **Blocking I/O**: DO NOT file write in `_physics_process`; use MetricsLogger thread.
- **Deep Nesting**: Max 2 levels; use guard clauses.
- **Hardcoded Paths**: Use Resource exports, not inline audio/config values.
