# EXAMPLES KNOWLEDGE BASE

## OVERVIEW
Reference implementations and demo scenes for the `debug_draw_3d` addon.

## STRUCTURE
- `DD3DDemo.gd`: Comprehensive showcase of visualization primitives (lines, boxes, spheres).
- `DD3DDemoCS.cs`: C# implementation variant for the same demo features.
- `demo_camera_movement.gd`: Reusable utility for free-look demo cameras.
- `demo_music_visualizer.gd`: Example of real-time data visualization using debug draw.

## WHERE TO LOOK
- **Implementation Examples**: Check `DD3DDemo.gd` for "best practice" usage of the `DebugDraw3D` API.
- **UI Integration**: `demo_settings_panel.gd` shows how to toggle debug layers at runtime.

## NOTES
- **NON-PRODUCTION**: These files are for reference only and are not part of the core game loop.
- **C# Reference**: Use `DD3DDemoCS.cs` if working on C# bindings or porting logic.
