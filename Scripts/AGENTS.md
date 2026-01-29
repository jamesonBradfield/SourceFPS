# SCRIPTS KNOWLEDGE BASE

## OVERVIEW
Core logic for movement physics, procedural level generation, and metrics collection.

## STRUCTURE
- `fps_controller.gd`: Main character logic (Quake physics, states: GROUND, AIR, WALL_RUN, MANTLE).
- `BhopGym.gd`: Procedural gym generator using deterministic seeding and @tool guards.
- `MetricsLogger.gd`: Threaded CSV logging system for high-frequency physics data.
- `PhysicsTweaker.gd`: Runtime UI for live parameter tuning and configuration management.
- `ReplayManager.gd`: Playback engine for CSV-based movement replays.
- `BoostPad.gd` / `MovingPlatform.gd`: Gameplay obstacles loaded dynamically by BhopGym.

## WHERE TO LOOK
- **Physics Tuning**: `fps_controller.gd` (Movement Parameters group).
- **Procedural Logic**: `BhopGym.gd` (Obstacle generation logic).
- **Data Pipeline**: `MetricsLogger.gd` (Threading/I/O) and `ReplayManager.gd` (Parsing).

## CONVENTIONS
- **Signal Naming**: Use past-tense for events (`landed`, `jumped`, `successful_bhop`).
- **State Machines**: Use `enum State` and `match` statements for physics branching.
- **Parameter Grouping**: Use `@export_group` to organize tuning parameters in the inspector.
- **Dynamic Loading**: Use `load()` for obstacles in `BhopGym.gd` to avoid circular dependencies.

## ANTI-PATTERNS
- **Momentum Clamping**: NEVER set `velocity` directly during wall transitions; use `maxf(current, target)` to preserve speed.
- **Blocking I/O**: DO NOT perform file writes in `_physics_process`; use the `MetricsLogger` thread.
- **Nesting**: Avoid nesting > 2 levels; use guard clauses in physics calculation loops.
