# The interface for 2D programs

[Release 3 and Release 4](Release-3-4.md) · [Module guide](../../modules/mrknlib/README.md) · [Feature tracker](Parity.md)

This note lists the new calls for 2D programs and the rules they follow. [#104](https://github.com/markinspencer/mrknlib/issues/104) locks them.
Existing calls stay as their [guides](../../modules/mrknlib/README.md) describe them.

**The new calls are designed and type-checked. They are not built yet.** Nothing here has run or been seen on the screen.
#104 locks the calls after the review and after they compile in the module.

One thing in existing code can break: a variable that stores `draw_rectangle` without a type, because there are now two
calls with that name. Give the variable the type of the call you want. 112 example and fixture programs give the same
type-check result with and without the new calls on both renderers.

## Rules

1. **Promise.** Locked calls keep their name, parameters, defaults, results and struct fields. Later work adds new calls.
   Enums may gain values at the end. An `if #complete` over such an enum then needs the new case.
2. **Errors.** A failed call queues nothing and returns a reason. The text stays valid until the temporary storage is reset.
   A clipped or invisible draw succeeds. On Direct3D 12 a new drawing call returns one common error before it changes
   anything. `draw_rectangle` with a `Rectangle`, shapes and the camera may work there if they need no backend change.
3. **Scopes.** Only one scope of each kind is open at a time. Its end call restores the default. An unclosed scope discards
   the frame. `begin_target` starts without camera, blend, clip or effect, and `end_target` restores the outer ones.
   A 3D view cannot start inside one of these scopes.
4. **Camera.** `begin_2d` moves, turns and scales every 2D draw, including text. Widths and radii scale with the zoom.
5. **Clip.** The area uses drawing units, or texels in a target, and ignores the camera. `clear_background` respects the
   clip and ignores camera, blend and effect.
6. **Targets.** Stored colors are multiplied by alpha, as today. `resume_target` keeps the contents. A target that was
   never drawn starts transparent. `render_size` gives the pixels of the window or of the active target.
7. **Blending.** Colors passed to draws stay straight. `begin_custom_blend` applies its factors to the stored values
   without a further change.

   | Mode | Color | Alpha |
   | --- | --- | --- |
   | `ALPHA` | Source times its alpha, over | Over |
   | `ADDITIVE` | Source times its alpha, plus destination | Sum |
   | `MULTIPLIED` | Source times destination, plus destination times one minus source alpha | Unchanged |
   | `ADD_COLORS` | Source plus destination | Sum |
   | `SUBTRACT_COLORS` | Source minus destination | Unchanged |
   | `PREMULTIPLIED` | Source as given, over | Over |

8. **Shapes.** Angles are in radians and run clockwise on the screen from `start_angle` to `end_angle`. `segments = 0`
   chooses the number. Triangles accept both windings.
   - The outline of a closed shape extends inward from its edge, as `draw_circle_outline` does today. Strips and splines
     are centered on their path, as `draw_line` is.
   - Joined strokes cover each pixel once. Joins are mitered up to four times the half width and beveled after that.
   - Repeated points are skipped. Fewer points than a shape needs is an error.
   - A radial gradient differs by at most 2 of 255 steps from the exact value.
   - `draw_pixel` covers the unit square at the floored position.
9. **Splines.** One span takes 2, 4, 4, 3 or 4 points in the order of `Spline_Kind`. Each further span adds 1, 1, 1, 2
   or 3 points. Other counts are an error.
10. **Sprite regions.** `source` is in texels, `destination` in drawing units and `origin` in destination units. A negative
    source width or height mirrors in place. `draw_sprite` and its integer source stay as they are.
11. **Sampling.** Samples stop half a texel inside a source that lies in the texture, so they never read texels outside it.
    A source that reaches outside the texture uses the wrap mode over the whole texture. Smaller mip levels can mix
    neighbors in an atlas. `TRILINEAR` and `anisotropy` above 1 need mip levels, otherwise the draw returns an error.
12. **Textures.** `texture_from_image` copies any uncompressed image and converts it to RGBA8. `update_texture` works
    between frames, keeps the handle and rebuilds existing mip levels. Targets come in `RGBA8` and `RGBA16F`.
    `read_texture` returns straight colors from the top row down. Free that image with `release_image`.
    `read_screen` and `take_screenshot` use the last presented frame and fail before the first one.
13. **Window.** Both existing open calls stay. `DEFAULT_WINDOW_FLAGS` describes what they do. An option that is not built
    yet returns an error and changes nothing. `set_window_flags(0, disable = .MINIMIZED | .MAXIMIZED)` restores the window.
    `window_resized` holds for one poll. Monitor numbers start at zero and stay valid until the displays change.
    Free a monitor name after use. A physical size of zero means unknown.
14. **Event waiting.** It is off by default. The first poll after switching it on returns at once. Later polls sleep until
    an event comes. It fails when the host reads the events.
15. **Limits.** The [last section](#not-covered-yet) names what these calls leave out.

## Camera, blending, clipping and targets

These calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105). The [module guide](../../modules/mrknlib/README.md#2d-camera) describes `Camera2`.

```jai
Blend_Mode :: enum u8 { ALPHA; ADDITIVE; MULTIPLIED; ADD_COLORS; SUBTRACT_COLORS; PREMULTIPLIED; }
Blend_Factor :: enum u8 {
    ZERO; ONE;
    SOURCE_COLOR; ONE_MINUS_SOURCE_COLOR; DESTINATION_COLOR; ONE_MINUS_DESTINATION_COLOR;
    SOURCE_ALPHA; ONE_MINUS_SOURCE_ALPHA; DESTINATION_ALPHA; ONE_MINUS_DESTINATION_ALPHA;
    CONSTANT_COLOR; ONE_MINUS_CONSTANT_COLOR; CONSTANT_ALPHA; ONE_MINUS_CONSTANT_ALPHA;
    SOURCE_ALPHA_SATURATE;
}
Blend_Operation :: enum u8 { ADD; SUBTRACT; REVERSE_SUBTRACT; MIN; MAX; }
Blend_Equation :: struct { source: Blend_Factor; destination: Blend_Factor; operation: Blend_Operation; }

begin_2d :: (camera: Camera2) -> bool, string;
end_2d :: () -> bool, string;
begin_blend :: (mode: Blend_Mode) -> bool, string;
begin_custom_blend :: (color: Blend_Equation, alpha: Blend_Equation, constant: Color = BLANK) -> bool, string;
end_blend :: () -> bool, string;
begin_clip :: (area: Rectangle) -> bool, string;
end_clip :: () -> bool, string;
clear_background :: (color: Color) -> bool, string;
resume_target :: (target: Texture) -> bool, string;
render_size :: () -> width: s32, height: s32;
```

**Covers in raylib:** `BeginMode2D`, `EndMode2D`, `BeginBlendMode`, `EndBlendMode`, `BeginScissorMode`, `EndScissorMode`, `ClearBackground`, `BeginTextureMode`, `GetRenderWidth`, `GetRenderHeight`.

## Shapes

These calls belong to [#105](https://github.com/markinspencer/mrknlib/issues/105). The existing `draw_rectangle`, `draw_line`, `draw_circle` and `draw_circle_outline` stay.

```jai
draw_rectangle :: (rectangle: Rectangle, color: Color, rotation: float32 = 0, origin: Vec2 = .{}) -> bool, string;
draw_rectangle_gradient :: (rectangle: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color, top_right: Color) -> bool, string;
draw_rectangle_outline :: (rectangle: Rectangle, thickness: float32, color: Color) -> bool, string;
draw_rounded_rectangle :: (rectangle: Rectangle, roundness: float32, color: Color, segments: s32 = 0) -> bool, string;
draw_rounded_rectangle_outline :: (rectangle: Rectangle, roundness: float32, thickness: float32, color: Color, segments: s32 = 0) -> bool, string;
draw_pixel :: (position: Vec2, color: Color) -> bool, string;
draw_line_strip :: (points: [] Vec2, thickness: float32, color: Color, closed: bool = false) -> bool, string;
draw_dashed_line :: (start: Vec2, end: Vec2, thickness: float32, dash: float32, gap: float32, color: Color) -> bool, string;
draw_eased_line :: (start: Vec2, end: Vec2, thickness: float32, color: Color) -> bool, string;
draw_triangle :: (a: Vec2, b: Vec2, c: Vec2, color: Color) -> bool, string;
draw_triangle_gradient :: (a: Vec2, b: Vec2, c: Vec2, a_color: Color, b_color: Color, c_color: Color) -> bool, string;
draw_triangle_outline :: (a: Vec2, b: Vec2, c: Vec2, thickness: float32, color: Color) -> bool, string;
draw_triangle_fan :: (points: [] Vec2, color: Color) -> bool, string;
draw_triangle_strip :: (points: [] Vec2, color: Color) -> bool, string;
draw_polygon :: (center: Vec2, sides: s32, radius: float32, color: Color, rotation: float32 = 0) -> bool, string;
draw_polygon_outline :: (center: Vec2, sides: s32, radius: float32, thickness: float32, color: Color, rotation: float32 = 0) -> bool, string;
draw_circle_gradient :: (center: Vec2, radius: float32, inner: Color, outer: Color) -> bool, string;
draw_circle_sector :: (center: Vec2, radius: float32, start_angle: float32, end_angle: float32, color: Color, segments: s32 = 0) -> bool, string;
draw_circle_sector_outline :: (center: Vec2, radius: float32, start_angle: float32, end_angle: float32, thickness: float32, color: Color, segments: s32 = 0) -> bool, string;
draw_ellipse :: (center: Vec2, radii: Vec2, color: Color) -> bool, string;
draw_ellipse_outline :: (center: Vec2, radii: Vec2, thickness: float32, color: Color) -> bool, string;
draw_ring :: (center: Vec2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, color: Color, segments: s32 = 0) -> bool, string;
draw_ring_outline :: (center: Vec2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32, thickness: float32, color: Color, segments: s32 = 0) -> bool, string;
Spline_Kind :: enum u8 { LINEAR; BASIS; CATMULL_ROM; QUADRATIC_BEZIER; CUBIC_BEZIER; }
draw_spline :: (points: [] Vec2, kind: Spline_Kind, thickness: float32, color: Color) -> bool, string;
set_shape_texture :: (texture: Texture = .{}, source: Rectangle = .{}) -> bool, string;
shape_texture :: () -> Texture, Rectangle;
```

**Covers in raylib:** `DrawPixel`, `DrawPixelV`, `DrawLineStrip`, `DrawLineBezier`, `DrawLineDashed`, `DrawTriangle`, `DrawTriangleGradient`, `DrawTriangleLines`, `DrawTriangleLinesEx`, `DrawTriangleFan`, `DrawTriangleStrip`, `DrawRectanglePro`, `DrawRectangleGradientV`, `DrawRectangleGradientH`, `DrawRectangleGradientEx`, `DrawRectangleLines`, `DrawRectangleLinesEx`, `DrawRectangleRounded`, `DrawRectangleRoundedLines`, `DrawRectangleRoundedLinesEx`, `DrawPoly`, `DrawPolyLines`, `DrawPolyLinesEx`, `DrawCircleGradient`, `DrawCircleSector`, `DrawCircleSectorLines`, `DrawCircleSectorLinesEx`, `DrawEllipse`, `DrawEllipseV`, `DrawEllipseLines`, `DrawEllipseLinesV`, `DrawEllipseLinesEx`, `DrawRing`, `DrawRingLines`, `DrawRingLinesEx`, `DrawSplineLinear`, `DrawSplineBasis`, `DrawSplineCatmullRom`, `DrawSplineBezierQuadratic`, `DrawSplineBezierCubic`, `DrawSplineSegmentLinear`, `DrawSplineSegmentBasis`, `DrawSplineSegmentCatmullRom`, `DrawSplineSegmentBezierQuadratic`, `DrawSplineSegmentBezierCubic`, `SetShapesTexture`, `GetShapesTexture`, `GetShapesTextureRectangle`.

`DrawLine` and `DrawLineV` use the existing `draw_line`. #105 still compares its thin lines with raylib.

## Sprites, textures and reading back

These calls belong to [#106](https://github.com/markinspencer/mrknlib/issues/106), `take_screenshot` to [#108](https://github.com/markinspencer/mrknlib/issues/108).

```jai
Texture_Wrap :: enum u8 { CLAMP; REPEAT; MIRROR_REPEAT; MIRROR_CLAMP; }
Sampling :: struct { filter: Texture_Filter; wrap_x: Texture_Wrap; wrap_y: Texture_Wrap; anisotropy: s32 = 1; }
Patch_Layout :: enum u8 { NINE; THREE_HORIZONTAL; THREE_VERTICAL; }
Patch :: struct { source: Rectangle; left: s32; top: s32; right: s32; bottom: s32; layout: Patch_Layout; }
Texture_Info :: struct { width: s32; height: s32; mip_levels: s32; format: Pixel_Format; is_target: bool; readable: bool; }
draw_sprite_region :: (texture: Texture, source: Rectangle, destination: Rectangle, origin: Vec2 = .{}, rotation: float32 = 0, tint: Color = WHITE, sampling: Sampling = .{}) -> bool, string;
draw_patch :: (texture: Texture, patch: Patch, destination: Rectangle, origin: Vec2 = .{}, rotation: float32 = 0, tint: Color = WHITE, sampling: Sampling = .{}) -> bool, string;
texture_info :: (texture: Texture) -> Texture_Info, error: string;
texture_from_image :: (image: Image) -> Texture, string;
create_render_target_with_format :: (width: s32, height: s32, format: Pixel_Format) -> Texture, string;
update_texture :: (texture: Texture, image: Image, region: Sprite_Source = .{}) -> bool, string;
generate_texture_mipmaps :: (texture: Texture) -> bool, string;
read_texture :: (texture: Texture) -> Image, error: string;
read_screen :: () -> Image, error: string;
take_screenshot :: (path: string) -> bool, string;
```

**Covers in raylib:** `DrawTextureEx`, `DrawTextureRec`, `DrawTexturePro`, `DrawTextureNPatch`, `SetTextureFilter`, `SetTextureWrap`, `IsTextureValid`, `IsRenderTextureValid`, `LoadTexture`, `LoadTextureFromImage`, `LoadRenderTextureEx`, `UpdateTexture`, `UpdateTextureRec`, `GenTextureMipmaps`, `LoadImageFromTexture`, `LoadImageFromScreen`, `TakeScreenshot`.

## Window and monitors

These calls belong to [#107](https://github.com/markinspencer/mrknlib/issues/107).

```jai
Window_Flags :: enum_flags u32 {
    RESIZABLE; HIGH_DPI; VSYNC; FULLSCREEN; BORDERLESS_FULLSCREEN; UNDECORATED; HIDDEN; MINIMIZED; MAXIMIZED;
    FOCUSED; UNFOCUSABLE; ALWAYS_ON_TOP; CLICK_THROUGH; ALWAYS_RUN; TRANSPARENT; MSAA_4X; INTERLACED;
}
DEFAULT_WINDOW_FLAGS :: Window_Flags.RESIZABLE | .HIGH_DPI | .VSYNC;
Monitor_Info :: struct { x: s32; y: s32; width: s32; height: s32; width_mm: s32; height_mm: s32; refresh_rate: float32; }
open_window_with_flags :: (title: string, width: s32, height: s32, flags: Window_Flags, host_events: bool = false) -> bool, string;
window_is_open :: () -> bool;
window_resized :: () -> bool;
window_flags :: () -> Window_Flags;
set_window_flags :: (enable: Window_Flags, disable: Window_Flags = 0) -> bool, string;
set_window_icon :: (images: ..Image) -> bool, string;
set_window_title :: (title: string) -> bool, string;
set_window_position :: (x: s32, y: s32) -> bool, string;
set_window_monitor :: (index: s32) -> bool, string;
set_window_size :: (width: s32, height: s32) -> bool, string;
set_window_min_size :: (width: s32, height: s32) -> bool, string;
set_window_max_size :: (width: s32, height: s32) -> bool, string;
set_window_opacity :: (opacity: float32) -> bool, string;
focus_window :: () -> bool, string;
native_window :: () -> *void;
window_position :: () -> x: s32, y: s32, ok: bool;
window_scale :: () -> Vec2, bool;
monitor_count :: () -> s32;
current_monitor :: () -> index: s32, ok: bool;
monitor_info :: (index: s32) -> Monitor_Info, error: string;
monitor_name :: (index: s32) -> string, error: string;
```

**Covers in raylib:** `InitWindow`, `SetConfigFlags`, `IsWindowReady`, `IsWindowFullscreen`, `IsWindowHidden`, `IsWindowMinimized`, `IsWindowMaximized`, `IsWindowFocused`, `IsWindowResized`, `IsWindowState`, `SetWindowState`, `ClearWindowState`, `ToggleFullscreen`, `ToggleBorderlessWindowed`, `MaximizeWindow`, `MinimizeWindow`, `RestoreWindow`, `SetWindowIcon`, `SetWindowIcons`, `SetWindowTitle`, `SetWindowPosition`, `SetWindowMonitor`, `SetWindowMinSize`, `SetWindowMaxSize`, `SetWindowSize`, `SetWindowOpacity`, `SetWindowFocused`, `GetWindowHandle`, `GetWindowPosition`, `GetWindowScaleDPI`, `GetMonitorCount`, `GetCurrentMonitor`, `GetMonitorPosition`, `GetMonitorWidth`, `GetMonitorHeight`, `GetMonitorPhysicalWidth`, `GetMonitorPhysicalHeight`, `GetMonitorRefreshRate`, `GetMonitorName`.

## Event waiting

This call belongs to [#108](https://github.com/markinspencer/mrknlib/issues/108).

```jai
set_event_waiting :: (enabled: bool) -> bool, string;
```

**Covers in raylib:** `EnableEventWaiting`, `DisableEventWaiting`.

## Not covered yet

| Missing | Where it goes |
| --- | --- |
| Custom shaders | [#109](https://github.com/markinspencer/mrknlib/issues/109), only as new calls |
| Vertical sync off, multisampling, transparent and interlaced windows | #107 after the preview. Their flags return an error until then. |
| Wrap modes and anisotropy for meshes | #106 after the preview |
| A filter for text and fractional text sizes | R5, as new calls |
| Pausing, pitch and pan of sounds | R7, as new calls |
| The new drawing calls on Direct3D 12 | [#110](https://github.com/markinspencer/mrknlib/issues/110) |
