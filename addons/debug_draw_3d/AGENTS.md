# DEBUG DRAW 3D KNOWLEDGE BASE

## OVERVIEW
Third-party GDExtension for runtime 3D/2D debug visualization.

## STRUCTURE
- `debug_draw_3d.gdextension`: Configuration mapping for cross-platform binaries.
- `libs/`: Contains 39 precompiled native libraries (.dll, .so, .dylib, .wasm).
- `README.md` / `LICENSE`: Upstream documentation and MIT license (DmitriySalnikov).

## WHERE TO LOOK
- **Binary Support**: Check `libs/` if native symbols fail to load on a specific platform.
- **API Reference**: See the `README.md` for full `DebugDraw3D` method list.

## NOTES
- **READ-ONLY**: Do NOT modify files in this directory. It is a vendored dependency.
- **Usage**: Reference globally via `DebugDraw3D` singleton (e.g., `DebugDraw3D.draw_sphere(...)`).
- **LODs**: The libraries are precompiled; any changes require upstream recompilation.
