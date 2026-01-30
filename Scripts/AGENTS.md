# LOGGING & DATA KNOWLEDGE BASE

## OVERVIEW
Threaded metrics collection, CSV data logging, and ghost replay playback system.

## STRUCTURE
- `MetricsLogger.gd`: Threaded CSV logger. Prevents I/O stalls in physics loop.
- `ReplayManager.gd`: Handles loading and playback of recorded player ghosts.
- `NieceRandomizer.gd`: Prototype tuner that randomizes parameters for playtest feedback.

## WHERE TO LOOK
- **CSV Format**: Header definition in `MetricsLogger._ready`.
- **Thread Loop**: `_thread_function` for non-blocking disk writes.
- **Replay Playback**: `_process_replay_frame` in `ReplayManager`.

## CONVENTIONS
- **Non-Blocking I/O**: NEVER write to files in `_physics_process`. Queue data to `MetricsLogger`.
- **Data Integrity**: Ensure CSV rows are flushed on project exit.
- **Replay Determinism**: Store `delta` per frame in replay data.

## ANTI-PATTERNS
- **Main Thread File Write**: DO NOT use `FileAccess` directly in player scripts.
- **Memory Leaks**: Ensure threads are joined correctly on exit.
