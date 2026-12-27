# Verify the standalone Jai consumer

## Build from clean copies

1. Export the same revision into two empty folders. Give one folder a name
   with a space, such as `mrknlib test`. Start with no `build/` in either copy.
2. In each folder, follow the [Windows x64 build and launch instructions](../../README.md#build-the-standalone-consumer).
   Check `$LASTEXITCODE` immediately after the build and again after launch.
   Both must be `0`. Confirm each build created its own `build\consumer.exe`.
   Verify that each run prints `RGBA 17 83 211 255`. The consumer supplies
   three distinct channel values and leaves alpha at its opaque default.

For a graphics application, follow the [relocatable package scenario](package.md).
It checks shaders, application assets, and both renderers after a move. The
[TrueType scenario](truetype.md) also checks the font package, its
attribution, DLL dependencies and measured text on both renderers.

## Test the import outside the checkout

Copy only `examples\consumer.jai` into a new folder outside both copies. In the
same PowerShell session, change to that folder. Try an empty module directory.

```powershell
New-Item -ItemType Directory -Path modules | Out-Null
jaic consumer.jai -import_dir modules -exe missing.exe
$LASTEXITCODE
Test-Path -LiteralPath .\missing.exe
```

Expect a diagnostic naming the missing `mrknlib` module, a nonzero exit code
(`1` with Jacket 0.47.0), and `False`. An unrelated compile error fails this check.

Use the full path to `modules` in the checkout with a space. Leave the copy of
`consumer.jai` unchanged.

```powershell
$modules = Read-Host 'Full path to the checkout modules folder'
jaic consumer.jai -import_dir "$modules" -exe consumer.exe -deps_file sources.txt
$LASTEXITCODE
Select-String -LiteralPath .\sources.txt -SimpleMatch 'consumer.jai','mrknlib\module.jai'
```

Expect exit code `0`. Verify that `sources.txt` lists the external consumer
and `mrknlib\module.jai` under the chosen module directory. Run the new program.

```powershell
.\consumer.exe
$LASTEXITCODE
```

Expect the same output and exit code as the clean builds.

After a module layout change, repeat the
[private state checks](rectangles.md#check-that-native-details-stay-private)
in the same session. Enter the same extracted `modules` path when prompted.

## Check Release 3 caller migrations

Use Jacket with each renderer and the [migration guide](../../modules/mrknlib/README.md#update-existing-callers-for-release-3).
Build the following cases separately with `-import_dir modules`.

| Old caller | Expected failure | Migrated check |
| --- | --- | --- |
| `Camera2.{.{18, 4}, 2}` | Missing fields | Run the [named literal](../../modules/mrknlib/cameras.md#update-positional-literals). Expect center (18, 4), zoom 2, rotation 0 and offset (0, 0). |
| `if #complete key ==` with one case per old member of `Key` | Incomplete switch | Start with the 71 names from `A` through `RIGHT_GUI` in declaration order. Add the [38 listed cases](../../modules/mrknlib/input.md#update-a-complete-key-switch). Expect a successful build and a zero key that prints as `NONE`. |
| Open imports of both modules and `Rectangle(null, 0, 0, 1, 1)` | Cannot call the type `Rectangle` | Build the [qualified Windows example](../../modules/mrknlib/collisions.md#rectangle) with `main :: () { draw_box(null); }`. Compile only. |

## Record the result

Record the revision, Windows build, architecture, tool versions, commands,
diagnostic, program output, and exit codes. Keep logs with absolute paths in
the [local run folder](../README.md#add-a-product-scenario). After saving the
evidence, remove only the disposable folders created for this check.
