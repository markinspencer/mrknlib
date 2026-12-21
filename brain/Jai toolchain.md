# Jai toolchain

Local observations on 2026-12-21

On Windows, check `jaic --version` for Jacket. It returned `0.32.0` here. Searching only for `jai` missed the installed compiler.

A temporary Jai program used SDL3 to initialize both Vulkan and Direct3D 12 devices. The test stopped before drawing a frame.
