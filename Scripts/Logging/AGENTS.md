# RUNTIME SYSTEMS KNOWLEDGE BASE

## OVERVIEW
Level hazards, procedural gym generation, and interactive environment elements.

## STRUCTURE
- `BhopGym.gd`: Procedural gym orchestrator. Uses `@tool` for in-editor generation.
- `BoostPad.gd`: Area3D speed booster.
- `MovingPlatform.gd`: Sine-based oscillating platforms.
- `PlayerResetZone.gd`: Trigger for player death/respawn.

## WHERE TO LOOK
- **Gym Generation**: `_generate_gym` and `_create_platform` in `BhopGym.gd`.
- **Difficulty Scaling**: `difficulty_start` and `difficulty_end` exports.
- **Platform Physics**: `MovingPlatform.gd` animation logic.

## CONVENTIONS
- **Tool Guards**: ALWAYS check `if Engine.is_editor_hint():` before running generation logic.
- **Dynamic Obstacles**: Obstacles are loaded via `res://` paths in `BhopGym.gd`.
- **Signal Interaction**: Level elements should signal the player via `body_entered` on Area3D.

## ANTI-PATTERNS
- **Static Baking**: DO NOT bake static collision for procedural elements; use `create_trimesh_collision()`.
- **Editor-Only Crashes**: Ensure `@tool` scripts handle missing nodes gracefully.
