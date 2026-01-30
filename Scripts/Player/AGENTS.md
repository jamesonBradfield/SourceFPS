# PLAYER COMPONENT KNOWLEDGE BASE

## OVERVIEW
Core physics and camera effects. Implements Quake-style air acceleration and modern movement mechanics.

## STRUCTURE
- `fps_controller.gd`: Core physics orchestrator. Delegates to camera/audio.
- `camera_controller.gd`: FOV shifting, view bob, and wall-run roll effects.
- `audio_manager.gd`: 8-player polyphonic pool for footsteps and wind.
- `Resources/`:
    - `movement_config.gd`: Physics parameters (acceleration, friction, speeds).
    - `player_audio_config.gd`: Audio assets and pitch variance settings.

## WHERE TO LOOK
- **Movement Physics**: `_handle_ground_physics`, `_handle_air_physics`, `_handle_wall_run_physics`.
- **Camera Effects**: `_update_fov`, `_apply_roll`.
- **Audio Pool**: `play_sfx` in `audio_manager.gd`.

## CONVENTIONS
- **Component Delegation**: `fps_controller` MUST NOT handle camera/audio logic directly.
- **Signal Naming**: Past-tense for physics events (`landed`, `jumped`, `successful_bhop`).
- **State Machine**: Uses `enum State` for physics branching.
- **Momentum Preservation**: Always use `maxf(current, target)` when transitioning states to prevent speed loss.

## ANTI-PATTERNS
- **Hardcoded Constants**: DO NOT use magic numbers for physics; use `movement_config`.
- **Direct Velocity Clamping**: NEVER set `velocity = Vector3.ZERO` unless stopping completely.
