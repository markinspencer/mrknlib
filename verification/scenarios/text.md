# Verify text drawing on Windows

For default and explicit text in the same frame on both renderers,
run the [default font checks](default-font.md).

Use a Windows x64 desktop with one drawable pixel per logical unit.
Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer)
and [SDL3 and Vulkan setup](../../README.md#set-up-window-and-graphics-tools).
Run the [measurement checks](measure.md) first. Use the same
[font](../../assets/fonts/6x13.bdf) and clean checkout for drawing.

## Capture the fixture

Run these commands from the project root in a fresh PowerShell session.
Leave the [fixture](../fixtures/text.jai) at 320 by 160. It opens twice
and closes automatically.

```powershell
powershell.exe -NoProfile -File tools\build-shaders.ps1
if ($LASTEXITCODE) { throw 'Shader build failed' }
jaic verification/fixtures/text.jai -import_dir modules -exe build/text-check.exe
if ($LASTEXITCODE) { throw 'Fixture build failed' }

$run = New-Item -ItemType Directory -Path "verification/runs/issue-25/$(Get-Date -Format yyyyMMdd-HHmmss)"
$log = Join-Path $run.FullName 'text.log'
$env:SDL_WINDOW_ACTIVATE_WHEN_SHOWN = '0'
$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation;VK_LAYER_LUNARG_api_dump'
$env:VK_LAYER_VALIDATE_SYNC = '1'
$env:VK_KHRONOS_VALIDATION_REPORT_FLAGS = 'error,warn,info'
$env:VK_APIDUMP_FLUSH = 'true'
$env:VK_APIDUMP_DETAILED = 'true'
.\build\text-check.exe $run.FullName > $log 2>&1
if ($LASTEXITCODE) { throw "Check $log" }
Select-String -LiteralPath $log -Pattern '^Vulkan |pixels matched|all pixels RGB|^Released|^PASS|Validation Enabled|Synchronization|Object lifetime|VUID|SYNC-HAZARD|^vkDestroyInstance'
```

Expect `PASS Vulkan text`, two Vulkan device reports, and ten BMPs.
The [capture helper](../fixtures/capture/module.jai) compares all 51,200
client pixels in each frame it saves. The expected RGB values use literal
bitmap rows from the BDF. Allow no difference in any channel.

## Inspect the guides and glyphs

Check that `blank.bmp` contains only RGB (12, 18, 30). The fixture
draws empty text, spaces, and a newline. It also checks that drawing
outside a frame or at scale zero fails with a diagnostic.

Open `sample-0.bmp`. Count from zero at the top left. `Café ?` and `A B` are
two texts, each placed at the measured bottom of the one before. The filled
rectangles show the measured bounds of both. Compare the gray baseline guides
and the first lit pixel in each accent.

| Scale | Origin | Width by height | Baseline rows | Accent pixel | Ink RGB |
| --- | --- | --- | --- | --- | --- |
| 1 | 48, 40 | 36 by 26 | 51, 64 | 69, 42 | 24, 210, 180 |
| 2 | 116, 40 | 72 by 52 | 62, 88 | 158, 44 | 172, 144, 36 |

The first accent row is `10` in hex, with its only bit at column 3.
The larger glyphs blend two thirds of (246, 198, 30) over (24, 36, 48).
Look for a gap between A and B on the second line. Check the white A
at (-2, -5) and its double-size copy at (314, 148). The window clips
the left and top of the first and the right and bottom of the second.

These pictures and those of `fallback`, `released`, `edge` and `blank` are the
same as in `v0.2.1`, on both renderers and with the same draw counts. To compare
them, build the fixture of that version from `git archive v0.2.1`. The
[text example](../../examples/text.jai) places its lines in the same way and
looks as it did there.

`one_text.bmp` draws the same lines as one text, `Café ?\nA B`. As in raylib the
second line then starts 2 pixels lower. The bounds are 36 by 28 with baselines on
rows 51 and 66, and 72 by 54 with baselines on rows 62 and 90.

Compare the upper-left A in `sample-0.bmp` with the one in `sample-1.bmp`.
The first draw starts at (-33554444, -16777250) and skips 1,118,483
newlines followed by 5,592,407 spaces. With a 6-pixel advance and
15 pixels from line to line, the A lands at exactly (-2, -5).

```text
x = -33554444 + 5592407 × 6  = -2
y = -16777250 + 1118483 × 15 = -5
```

The later batched frames draw A directly at (-2, -5). All pixels must
match. Rounding either large offset too early shifts the clipped glyph.

In `fallback-0.bmp`, the blue sprite starts at (224, 40). The new
text starts with Z. The missing snowman and malformed byte `FF` each
produce one question mark. The following é must still render.
Expect `Z??é` at scale 2 with two substitutions. Pixel (224, 44)
shows the coral rectangle drawn over Z. Pixel (226, 44) stays white.

Open `edge.bmp`. Expect only the top-left 5 by 11 pixels to be white.
The last lit cell of A is in column 4, row 10. At size 13,631,488, which
is 1,048,576 times the base size, and origin (-5242875, -11534325), its
right and bottom edges land just inside the window.

```text
right  =  -5242875 +  5 × 1048576 =  5
bottom = -11534325 + 11 × 1048576 = 11
```

An edge that is off by five pixels erases the visible part.

## Verify cache reuse and retirement

The fixture measures both sizes on each sample frame. The first frame
of each group uses batch limit 1. The next 32 use the default limit.
Compare native draws with `frame_stats()` and check the captures before
and after batching.

The sample has six rectangles, sixteen visible glyphs, and one sprite.
Expect 23 draws at limit 1 and three batches at the default limit.
The fallback group adds four glyphs over the sprite and one rectangle
over the text. Expect 28 draws at limit 1 and five at the default limit.
The clipped cell takes one draw and the frame of `one_text.bmp` three. The
final frame repeats the five draws of the fallback group.

```powershell
$draws = 0
$frame = 1
$created = $uploaded = $retired = $reported = @()
$counts = foreach ($line in Get-Content -LiteralPath $log) {
    if ($line -match '^vkCmdDraw\w*\(') { $draws++ }
    if ($line -match '^vkCreateImage\(') { $created += $frame }
    if ($line -match '^vkCmdCopyBufferToImage\(') { $uploaded += $frame }
    if ($line -match '^vkDestroyImage\(') { $destroying = $true }
    elseif ($destroying -and $line -match '^\s+image:') {
        $destroying = $false
        if ($line -notmatch ' 0+$') { $retired += $frame - 1 }
    }
    if ($line -match '^rectangles \d+ draws (\d+)') { $reported += $Matches[1] }
    if ($line -match '^vkQueuePresentKHR\(') {
        if ($line -notmatch 'VK_SUCCESS') { throw $line }
        $draws
        $draws = 0
        $frame++
    }
}
$expected = @(0,23) + (@(3) * 32) + 28 + (@(5) * 32) + @(1,3,5)
if ($draws -or ($counts -join ',') -ne ($expected -join ',') -or
    ($reported -join ',') -ne ($counts -join ',')) { throw "Draws $counts reported $reported" }
if (($created -join ',') -ne '1,2,70,70' -or ($uploaded -join ',') -ne '1,2,70,70' -or
    ($retired -join ',') -ne '69,69,70,70') { throw "Created $created uploaded $uploaded retired $retired" }
foreach ($name in 'sample','fallback') {
    $hashes = foreach ($i in 0,1,32) {
        (Get-FileHash -ErrorAction Stop -LiteralPath "$run\$name-$i.bmp").Hash
    }
    if ($name -eq 'fallback') {
        $hashes += (Get-FileHash -ErrorAction Stop -LiteralPath "$run\released.bmp").Hash
    }
    if (($hashes | Select-Object -Unique).Count -ne 1) { throw "Image mismatch for $name" }
    "$name $($hashes[0])"
}
```

The script leaves out `vkDestroyImage` with an empty handle, which does nothing.

In the log, identify the 1 by 1 sprite and the font atlas by extent
and `pImage` in `vkCreateImage`. Match each upload by `dstImage`.
Expect one sprite upload before the blank frame and one atlas upload
before the first visible text. Frames 3 through 69 reuse the atlas,
including the first Z on frame 35. Check that no queue or device idle
wait occurs in those frames.

Frame 70 reopens the window and draws with the same font. Check for
one new sprite and one new atlas. The fixture releases the font before
`end_frame(owner)` and checks that another draw and release fail. In
`text.log`, find the `vkQueueSubmit` fence after `Released queued font`.
Check that a later successful `vkWaitForFences` includes that fence
with `waitAll` set to 1 before `vkDestroyImage` frees the atlas.
The earlier upload can use the same fence.

## Confirm a changed glyph fails

In a disposable copy, change the first `10` bitmap row to `00` only in
`ENCODING 233` (é). Leave the advances unchanged. Run the fixture in a
fresh output folder. Expect exit code 1 and a pixel mismatch at (69, 42)
in `sample-0.bmp`. Restore the original bytes, check the
[font hash](../../assets/fonts/README.md), and repeat the passing run.

## Inspect the example

Set `$env:VK_INSTANCE_LAYERS = 'VK_LAYER_KHRONOS_validation'` before
running the [text example](../../README.md#draw-text). Check the gold
heading and the mint é and question mark. Resize, minimize, and restore
the window. Verify that the block stays centered. Close the window.

Confirm active synchronization and object lifetime validation.
Investigate any warning, error, or hazard. A missing capture, inactive
layer, or timeout leaves the check open. Keep the revision, Windows
build, driver, logs, and images in the [run folder](../README.md#add-a-product-scenario).
Close the session to clear the overrides. Stop only a hung process you started.
