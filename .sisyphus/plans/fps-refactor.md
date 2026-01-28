# FPS Controller Refactor & Logic Flattening

## TL;DR

> **Quick Summary**: Refactoring the FPS movement controller to eliminate deep nesting and decouple disparate logic (gravity, input, jumping, movement) into focused, readable functions using guard clauses.
> 
> **Deliverables**:
> - Refactored `Scripts/fps_controller.gd` with flattened logic.
> - Minor cleanup of `Scripts/mouse_focus_handler.gd`.
> 
> **Estimated Effort**: Short
> **Parallel Execution**: NO - sequential refactor of core script.

---

## Context

### Original Request
The user noted that the code has become nested and disparate logic has been added to the process functions. They want a cleaner structure using early returns.

### Interview Summary
**Key Discussions**:
- **Diagnosis**: `_physics_process` currently handles gravity, timers, jump buffering, bhop detection, and movement branches (ground/air) in a single nested block.
- **Solution**: Extraction into helper functions and conversion of `if/else` blocks into guard clauses (early returns).
- **Secondary Task**: Minor consistency check/cleanup of `mouse_focus_handler.gd`.

---

## Work Objectives

### Core Objective
Improve codebase maintainability and readability by flattening nested logic and separating concerns in the movement controller.

### Concrete Deliverables
- `Scripts/fps_controller.gd`: Refactored `_input`, `_physics_process`, and new helper methods.
- `Scripts/mouse_focus_handler.gd`: Flattened toggle logic.

### Definition of Done
- [ ] Logic is functionally identical to the current version.
- [ ] No function in `fps_controller.gd` has more than 2 levels of indentation (excluding signal emitters).
- [ ] All "Air Control", "Jump Buffer", and "Bhop Signal" features remain functional.

### Must Have
- Early returns for mouse look.
- Extraction of timer management.
- Extraction of jump/bhop logic.
- Extraction of movement branching.

### Must NOT Have (Guardrails)
- NO functional changes to physics values or behavior.
- NO removal of existing features.

---

## Verification Strategy

### Test Decision
- **Infrastructure exists**: NO
- **User wants tests**: NO
- **QA approach**: Manual verification of movement behavior.

---

## TODOs

- [ ] 1. Refactor fps_controller.gd Input
  - Extract mouse look to `_handle_mouse_look(event)`.
  - Use early return if event is not `InputEventMouseMotion`.
  
  **References**:
  - `Scripts/fps_controller.gd:27-38`

- [ ] 2. Extract Physics Process Helpers
  - Create `_update_timers(delta)`.
  - Create `_apply_gravity(delta)`.
  - Create `_handle_jump()`.
  - Create `_handle_movement(delta)`.
  
  **References**:
  - `Scripts/fps_controller.gd:39-68`

- [ ] 3. Flatten Physics Logic
  - Rebuild `_physics_process` as a sequence of function calls.
  - Use early returns inside helper functions (e.g. `if not is_on_floor(): _handle_air_movement()`).
  
  **References**:
  - `Scripts/fps_controller.gd:47-66` (The nesting zone).

- [ ] 4. Clean up mouse_focus_handler.gd
  - Flatten the `if/else` logic in `_process`.

---

## Success Criteria

### Final Checklist
- [ ] `_physics_process` is a flat list of function calls.
- [ ] All movement features (bhop, air control) still work.
- [ ] Signal `successful_bhop` still emits.
