---
status: Complete
priority: Normal
milestone: M9 Direct3D 12 and release verification
depends_on: [T-038]
owner:
question:
reviewer:
---

## Outcome

A Windows caller can select Direct3D 12 explicitly and present frames.

## Scope

Add the native device, queues, swapchain, synchronization, lifetime management and DXIL build path. Keep Vulkan selectable on the same machine.

## Acceptance checks

- [x] Confirm which backend actually ran. Inspect distinct clear colors, resize, minimize, restore and shutdown with diagnostics enabled where available.
- [x] Exercise initialization failure. An explicit backend request must report failure rather than silently running a different backend. Verify Vulkan still starts.

## Context

[Release backlog](../Plans/Backlog.md) · [Specification](../Plans/Specification.md) · [Architecture](../Plans/Architecture.md)

## Human input

The user approved requesting an administrator prompt to install
Windows Graphics Tools for Direct3D 12 diagnostics. Both the
system and isolated SDK builds initially reported 0x887A002D.
Keep restarts disabled. Check the actual debug interfaces again
and repeat affected tests after setup.

## Checkpoint

T-039 passed on 1373eeb. All three worker branches are integrated. Desktop and GPU access are released. Both debug layer probes reported missing components.

## Progress and verification

### Explicit selection and native checks

The device branch (`3a702da`), build and selection branch
(`d53a5a3`) and verification branch (`f3fbfae`) share the
same logical draw types. The [renderer procedure](../../verification/scenarios/renderers.md)
builds one source with `- mrkn_backend=d3d12` or
`- mrkn_backend=vulkan`. Omitting the option keeps Vulkan.
Unknown and repeated options failed by name. At this revision
Direct3D 12 supports clear and present. A request for geometry
reports an error. The previous frame stays intact and a later
clear still works.

- Direct3D 12 selected the NVIDIA GeForce RTX 2060 on Windows
  x64 build 26200, driver 32.0.16.1088. Jacket 0.47.0 used the
  Windows SDK, DXGI and Direct3D 12 bindings. Two RGBA8 UNORM
  buffers use a direct queue, transitions and one command allocator.
  Reuse, resize and teardown wait for the preceding fence.
  Two sessions each completed fence 41/41 with zero device
  references. The client skipped drawing at zero extent.
- All twelve captures on system Direct3D 12, application-local
  Agility and validated Vulkan matched by hash. Both color clears
  survived a 32 KiB scratch overwrite between them. The device
  tracked 400 by 240, 520 by 320 and 360 by 200 pixels through
  resize, minimize, restore and reopen.
- An invalid feature level caused `D3D12CreateDevice` to fail
  with HRESULT 0x80070057. A second attempt in the same window
  presented both colors. A missing Vulkan loader path blocked
  Vulkan startup and left Direct3D 12 functional. Separate injected
  signal and wait failures deferred teardown. Retry completed
  the previous fence before releasing device resources.
- Both selections built without the other renderer's sources.
  The executable import tables exclude the other API. Here the
  Vulkan presentation path loaded `d3d12.dll` inside
  `vkCreateSwapchainKHR`. This also happened at Vulkan-only
  revision `4465797`. See `checks/transitive.log`. No system DLLs
  were removed.
- The [shader build](../../shaders/README.md) produced eleven
  DXIL modules in `build/dxil`. The eleven SPIR-V modules and
  effect digest stayed byte-identical to the prior build. The
  Windows SDK and Vulkan SDK DXC builds both produced DXIL.
  Stage signatures, legal constant and pass-through effects,
  malformed and incompatible inputs, stale output removal and
  recovery were checked. The clear path needs no shader files.

### Diagnostics available on this host

Both system and isolated Agility 1.621.0 probes reported missing
debug support. Windows reported the administrator prompt canceled
before DISM launched. No operating system change or restart took
place. The Direct3D 12 and DXGI debug layers were unavailable.
The Windows SDK layout and diagnostic queue tests exercised the
message reader separately. No live Direct3D debug validation
or physical GPU removal is claimed. The Vulkan validation layer
ran with synchronization and object lifetime checks. Local
commands and proof are under `verification/runs/T-039/` in
`device/`, `select/` and `checks/` in the worker checkouts.

### Independent review

Both reviewers passed `1373eeb42ce75517f666466dd9de81b5eb61480a`
against `8aa6360114e27796536e91a9c032f11ef842625e`.
The latter adds only the user decision to the original assignment
on `c35ef13`. See `verification/runs/T-039/` for both reviews.

- review_dx_frames, `native/verdict.txt`, PASS.
  All 1,337,600 RGB pixels per renderer matched across twelve
  frames. Device creation, partial buffer acquisition and resize
  failed with actionable errors and recovered within the same
  native window. Injected signal, wait and presentation failures
  recovered. The renderer waited for its work and released its
  device. Vulkan synchronization, object lifetime, four interrupted
  frame probes and representative 2D, texture, effect, 3D, input
  and batching regressions passed. Escape was directed to the
  fixture window. A background key message with no window ID
  was ignored. There was no foreground keyboard test.
- review_dx_build, `offline/verdict.txt`, PASS.
  Independent builds and exclusion of the unselected sources,
  executable imports, six invalid configurations, ordinary,
  spaced and external callers, missing imports, private names,
  82 native layout checks, the synthetic debug queue, seven
  shader signature pairs, invalid builds and the peer captures
  passed. The standalone color client imports neither renderer.
- Both checked the board, local links and all 15 workspace tests.
  The [Jai toolchain note](../Jai%20toolchain.md) records the
  main-program restriction on debug imports and how to check
  a renderer dependency when the driver loads another DLL.
  The existing Vulkan-specific readback fixtures need corresponding
  checks for Direct3D 12 in the 2D port.
