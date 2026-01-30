# Plan: Refactor BhopGym to Physics-Based Generation

## TL;DR

> **Quick Summary**: Refactor `BhopGym.gd` to generate levels based on `MovementConfig` physics parameters instead of arbitrary units.
> 
> **Deliverables**:
> - Updated `BhopGym.gd` with `MovementConfig` export.
> - New helper `_calculate_max_jump_distance()` using kinematic equations.
> - Refactored `_generate_linear()` using difficulty scaling (0.0-1.0) and height variation.
> 
> **Estimated Effort**: Short
> **Parallel Execution**: Sequential (Single file refactor)

---

## Context

### Original Request
Refactor `BhopGym.gd` to use physics-based procedural generation using `MovementConfig`.
User provided code for `_calculate_max_distance` (missing, will be derived).

### Strategy
- **Derivation**: Since user code is missing, we will implement standard kinematic equations:
  - `Time in Air = 2 * jump_impulse / gravity`
  - `Max Distance = ground_speed * time_in_air`
  - `Height Limit = (jump_impulse^2) / (2 * gravity)`
- **Difficulty**: Replaced `gap_increment` with `difficulty_curve` (0.0 to 1.0).
  - 0.0 = 50% max distance (safe)
  - 1.0 = 98% max distance (perfect jump required)

---

## Work Objectives

### Core Objective
Make `BhopGym` generation adapt automatically to changes in `MovementConfig`.

### Concrete Deliverables
- `Scripts/Runtime/BhopGym.gd`: Refactored generation logic.

### Must Have
- `movement_config` export variable.
- Fallback to default physics if config missing.
- Safety margin (never generate physically impossible jumps).
- Height variation support.

### Must NOT Have
- Impossible jumps (distance > max_distance or height > max_height).

---

## Verification Strategy

### Automated Verification Only
- **Verification**: Use `interactive_bash` or `godot` headless to verify the tool script runs without errors.
- **Math Check**: Verify calculated `max_distance` matches expected values for standard gravity/speed.

---

## TODOs

- [ ] 1. Update BhopGym Exports & Helpers
  
  **What to do**:
  - Add `@export var movement_config: MovementConfig`.
  - Add `@export_range(0.0, 1.0) var difficulty: float = 0.5`.
  - Add `@export var max_height_variation: float = 2.0`.
  - Implement `_get_gravity() -> float`.
  - Implement `_calculate_max_jump(height_diff: float) -> Dictionary`:
    - Returns `{ "max_dist": float, "possible": bool }`.
    - Uses `dy = vy*t - 0.5*g*t^2` and `dx = vx*t`.

  **Recommended Agent Profile**:
  - **Category**: `quick`
  - **Skills**: `godot-scripting`

  **Acceptance Criteria**:
  - `_get_gravity()` returns valid float (9.8 or project setting).
  - `_calculate_max_jump(0.0)` returns `(2 * impulse / gravity) * speed`.
  - `_calculate_max_jump(100.0)` returns `possible: false` (assuming standard jump).

  **References**:
  - `Scripts/Player/Resources/movement_config.gd` (Physics source)

- [ ] 2. Refactor Generation Logic
  
  **What to do**:
  - Rewrite `_generate_linear()`:
    - Loop through `platform_count`.
    - Calculate random `height_diff` within `+/- max_height_variation`.
    - Check if `height_diff` is possible (must be < `max_jump_height`).
    - Calculate `max_dist` for that height.
    - Apply `difficulty` scaler: `current_gap = max_dist * (0.5 + 0.5 * difficulty)`.
    - Place platform.
  - Update `_randomize_params_from_seed()` to randomize `difficulty` instead of `start_gap`.

  **Recommended Agent Profile**:
  - **Category**: `quick`
  - **Skills**: `godot-scripting`

  **Acceptance Criteria**:
  - Generator runs without errors in editor (`tool` mode).
  - Platforms generated with varying heights and gaps.
  - "Gap" labels reflect the new distances.

  **Verification**:
  ```bash
  # Check if script parses
  godot --headless --script Scripts/Runtime/BhopGym.gd --quit
  ```
