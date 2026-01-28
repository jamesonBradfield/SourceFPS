# Movement Tuning and Bhop Feedback

## TL;DR

> **Quick Summary**: Tuning the FPS movement physics for more responsive air-strafing and direction swapping, while adding a jump buffer and a "success" signal for visual/audio effects.
> 
> **Deliverables**:
> - Optimized movement parameters in `fps_controller.gd`.
> - Jump input buffering logic.
> - `successful_bhop` signal implementation.
> 
> **Estimated Effort**: Short
> **Parallel Execution**: NO - sequential updates to physics logic.

---

## Context

### Original Request
The user feels direction changes while strafing/bhopping are too difficult and often result in speed loss. They want a "signal" for successful bhopping to trigger effects.

### Interview Summary
**Key Discussions**:
- **Diagnosis**: The current `air_speed_limit` (0.85) acts as a weak "toothpick" against momentum when trying to reverse direction.
- **Solution**: Increasing the air speed limit to allow more "bite" when turning.
- **Consistency**: Adding a jump buffer so the player doesn't have to be frame-perfect to maintain speed.

---

## Work Objectives

### Core Objective
Make FPS movement feel "snappy" and rewarding by allowing faster direction swaps in the air and providing clear feedback for successful bunnyhops.

### Concrete Deliverables
- `Scripts/fps_controller.gd`: Updated `@export` variables and physics logic.
- Signal declaration: `signal successful_bhop(current_speed)`

### Definition of Done
- [ ] Direction changes in air feel responsive (can swap A/D without massive speed loss).
- [ ] Jump buffer allows jumping ~0.1s before hitting ground.
- [ ] Signal fires exactly once per successful bhop.

### Must Have
- Higher `air_speed_limit`.
- Jump input buffering (0.1s window).
- Maintenance of horizontal velocity on landing.

### Must NOT Have (Guardrails)
- Infinite speed exploits (keep a soft cap on total horizontal velocity if needed).
- Breaking existing ground movement.

---

## Verification Strategy

### Test Decision
- **Infrastructure exists**: NO
- **User wants tests**: NO
- **QA approach**: Manual verification via interaction and signal monitoring.

### Automated Verification (Agent-Executable)

**For Signal Verification**:
```bash
# Agent runs a script to check if the signal exists and is callable
godot --headless -s Scripts/test_signal.gd
```

**For Physics Verification**:
```bash
# Agent inspects the exported variables to ensure they are updated
grep "air_speed_limit" Scripts/fps_controller.gd
```

---

## TODOs

- [ ] 1. Tune Movement Parameters

  **What to do**:
  - Update `air_speed_limit` to `30.0`.
  - Update `air_acceleration` to `10.0` (scaled for the higher limit).
  - Add `bhop_buffer_time: float = 0.1` export.

  **Recommended Agent Profile**:
  - **Category**: `quick`
  - **Skills**: [`none`]
  - **Reason**: Simple value tuning in a single file.

  **References**:
  - `Scripts/fps_controller.gd:10-11` - Air parameters.

  **Acceptance Criteria**:
  - [ ] `air_speed_limit` is 30.0.
  - [ ] `air_acceleration` is 10.0.

- [ ] 2. Implement Jump Buffering

  **What to do**:
  - Add `_jump_buffer_timer` variable.
  - In `_input`, if "jump" is pressed, set timer to `bhop_buffer_time`.
  - In `_physics_process`, check if `is_on_floor()` AND `_jump_buffer_timer > 0`.

  **Recommended Agent Profile**:
  - **Category**: `unspecified-low`
  - **Skills**: [`none`]

  **References**:
  - `Scripts/fps_controller.gd:38-39` - Current jump logic.

  **Acceptance Criteria**:
  - [ ] Player jumps if button was pressed slightly before landing.

- [ ] 3. Add successful_bhop Signal

  **What to do**:
  - Declare `signal successful_bhop(speed: float)`.
  - Add logic to detect if a jump occurred on the same frame as landing while horizontal speed > `ground_speed`.
  - Emit signal.

  **Recommended Agent Profile**:
  - **Category**: `quick`
  - **Skills**: [`none`]

  **Acceptance Criteria**:
  - [ ] Signal is defined in the script.
  - [ ] Signal emits on preserved momentum jumps.

---

## Success Criteria

### Verification Commands
```bash
grep "signal successful_bhop" Scripts/fps_controller.gd
```
