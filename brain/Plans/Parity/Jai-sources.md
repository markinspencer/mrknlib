# What the public Jai sources establish

[Reuse audit](Jai.md) · [Specification](../Specification.md#official-jai-and-the-temporary-compiler) · [Tracker](../Parity.md)

**Reviewed 22 December 2026.** I found public examples from the language team and a detailed community guide. I could not locate a public, versioned Thekla language specification with a complete module reference or a public official toolchain to test. All current module matches remain **unconfirmed**. An unanswered question says nothing about whether the implementation exists.

## Authority and scope

1. **Release evidence.** For adoption, use the official Jai language rules and the module declarations, documentation and tests distributed by Thekla for a named release. Check which functions are implicit, which require an import and which call an external library. A language rule alone cannot establish which modules ship. Record the version, source location and a reproducible public caller.
2. **Historical first-party evidence.** Jonathan Blow's [Implicit Context demonstration](https://www.youtube.com/watch?v=ciGQCP6HgqI) links to [public source files](https://tinyurl.com/l9sw25d) from May 2015. Thekla's Abner Coimbre published [Testing the Jai Compiler](https://the-witness.net/news/2018/03/testing-the-jai-compiler/) in March 2018. The program and the section *Library Tests* include actual examples. Both sources describe earlier work. The [beta Q&A](https://www.youtube.com/watch?v=Wp9XD5FKZ2c) and [2024 compiler Q&A](https://www.youtube.com/watch?v=LPdMNsL5MgI) offer background, without a release inventory.
3. **Secondary evidence.** Ivo Balbaert's [The Way to Jai](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/00A_Preface.md#L1-L12) is a tutorial. This audit pins [revision 7cb2ea3](https://github.com/Ivo-Balbaert/The_Way_to_Jai/tree/7cb2ea307ddb8594c84770c328462090093c5d43). Its [version note](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/README.md#L12) limits the stated compiler check to the early chapters. Use [the module explanation](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/08A_Modules_-_Structuring_the_code_of_a_project.md#L1-L19) to distinguish imports from language features. Later examples give us things to try. The [external raylib chapter](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/35A_External_modules.md#L1-L13) relies on bindings and a DLL. It earns no coverage.
4. **Temporary compiler.** Existing Jacket builds establish how mrknlib behaves today. Exclude Jacket manuals, extension availability and performance results from evidence for official Jai. The earlier experiment with 112 math examples cannot establish official coverage or savings. No adoption decision depends on it.

The table links in the [audit](Jai.md) lead here. Each section identifies the exact subset we could substantiate. A reference to a topic applies only to the examples described. It makes no claim about the other functions in a range.

## Math

**Demo.** The entire 2015 `Math.jai` declares three float structs, `Vector2`, `Vector3` and `Vector4`. It contains no vector arithmetic. `Basic.jai` lines 66–78 declare foreign scalar functions including sine, cosine and square roots. A declaration of a foreign function does not establish a native Jai implementation.

**Guide.** [Section 6.2.10](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/06A_bool_and_number_types.md#L428-L435) describes constants, scalar functions, colors, vector, quaternion and matrix types, and matrix multiplication. No complete overload list, storage convention or error contract follows from that overview. Treat each [math case](Math.md) as open until measured against the official version.

## Vectors

**Guide examples.** [Section 24.2](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/24A_Operator_Overloading.md#L15-L56) uses addition, subtraction and scalar multiplication with `Vector3`. [Section 33.5.3](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L324-L343) combines 2D vector addition with scalar multiplication. Check `Vector3Add`, `Vector3Subtract`, `Vector3Scale`, `Vector2Add` and `Vector2Scale` first. A symmetric scalar operator says nothing about componentwise vector multiplication. No 4D operator follows from a 3D example.

## Time

**Demo.** `Basic.jai` lines 108 and 205–209 show a foreign clock and an integer millisecond sleep. **Guide.** [Measuring time](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/06B_Times_and_dates.md#L47-L87) demonstrates `seconds_since_init`, `current_time_monotonic` and duration conversion. Confirm the time origin and units. Frame pacing, cancellations and FPS accounting still belong to the caller's drawing loop.

## Random

**Guide only.** [Random numbers](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/06A_bool_and_number_types.md#L376-L426) illustrates seeding, integer generation and a floating range. The prose and the integer signature disagree on width. Check the actual result type and endpoint behavior. No evidence here for drawing a sequence without replacement.

## Memory

**Demo.** `Basic.jai` lines 93–108 route allocation, free and logging through context. `Preload.jai` lines 156–166 name allocator modes including resize. **Thekla.** The 2018 test article uses allocation and cleanup in a constructor and destructor example. **Guide.** [Allocation examples](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/11A_Allocating_and_freeing_memory.md#L121-L170) show explicit release. Verify allocator pairing, resize failure and callback lifetime separately.

## Files

**Demo.** `File.jai` lines 26–48 define open, close and `read_entire_file`. That reader uses Windows file calls and returns a string and success flag. `Basic.jai` line 211 shows directory changing. Check the success convention independently.

**Guide.** [File operations](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/27A_Working_with_Files.md#L8-L150) include read, write, size, existence, move and deletion. [Copy and traversal](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/27A_Working_with_Files.md#L297-L369) use file utilities. [Path handling](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/27A_Working_with_Files.md#L382-L404) separates the executable from the working directory. Test relocation from a different directory, paths outside ASCII, empty files and zero bytes before choosing representations.

## Strings

**Demo.** `Basic.jai` line 161 shows copying. `Print.jai` lines 249–264 distinguish printing from returning a formatted string. **Thekla.** The 2018 *Library Tests* section shows `String` joining and splitting with separators. These are direct historical leads for `TextJoin` and `TextSplit`.

**Guide.** [Byte operations](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/19A_Working_with_Strings.md#L169-L191), [builders](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/19A_Working_with_Strings.md#L264-L316) and [conversion, comparison, split, search and replacement](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/19A_Working_with_Strings.md#L404-L470) suggest where to look. A byte count or a single ASCII case conversion does not establish Unicode iteration. Distinguish borrowed slices, temporary storage and owned results.

## Window

**Demo.** `GL.jai` lines 1–5 and 65–92 show foreign calls for creating a window, polling, swapping and reading events. The event examples include keys, window changes and quit. **Guide.** [Window creation and input](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L762-L813) show a window, keyboard transitions and pointer information. The [SDL discussion](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L61-L76) gives no guarantee about the version of SDL, host event sharing or controller support in a future Jai package.

## Drawing

**Demo.** `GL.jai` declares foreign graphics entry points. **Thekla.** The 2018 article mentions graphics support without specifying our renderer pair. **Guide.** The [Simp example](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L197-L246) uses OpenGL. It shows [triangles](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L250-L313) and [quads](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L440-L455). The author [writes a circle helper](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L318-L376). Do not count the helper as a shipped primitive. No example here establishes compatible Vulkan and Direct3D 12 output or ownership.

## Images

**Demo.** `stb_image.jai` line 4 declares a foreign PNG loader. This is a binding. **Guide.** [Texture loading](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L845-L872) and a [textured quad](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L918-L955) illustrate one path through Simp. Inspect decoding separately from GPU upload. JPEG support, memory decoding, export and other formats each need their own proof.

## Colors

**Guide only.** [The Math summary](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/06A_bool_and_number_types.md#L428-L435) mentions color utilities. The examples use float vectors. There is no basis here to assume the 26 named RGBA byte values, a channel packing order or raylib's blend rounding.

## Fonts

**Thekla.** The 2018 article mentions font rendering. **Guide.** [The font example](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L815-L843) loads a TrueType file at a size and prepares and draws text. Investigate access to glyph bitmaps and metrics without a graphics context. A default font, atlas lifetime and CPU rendering remain separate responsibilities.

## Audio

**Demo.** `Wav_File.jai` line 109 starts `get_wav_header`, which examines the RIFF/WAVE data and provides format and sample information. **Thekla.** The article mentions audio playback. **Guide.** [Sound playback](https://github.com/Ivo-Balbaert/The_Way_to_Jai/blob/7cb2ea307ddb8594c84770c328462090093c5d43/book/33A_Graphical_modules.md#L995-L1127) shows WAV and Ogg examples around `Sound_Player` and `Wav_File`. The example defines its own loading and playback helpers. Check the actual decoder, streaming support and voice controls independently.

## Open

The review found no sufficiently specific evidence for this comparison in the sources above. Leave availability unknown. Check the official distribution before choosing an implementation. The project may still need a primitive, an adapter, a binding or a local implementation.

## Reproduce the source review

Follow the 2015 video's source link. Inspect the text of the 14 Jai files without executing them. The reviewed ZIP was 83,156 bytes. The SHA-256 digests below identify the exact inputs even if the host repackages the download. If a file differs, establish its provenance and repeat the affected comparisons.

| Input | SHA-256 |
| --- | --- |
| Demo ZIP | `0e663fe5305e5b468d9ad41e3cc356458d24410deffe115f1a56e918ce698a32` |
| Math.jai | `7e3990bf428b042da83c5d9b5fe7d31913cda028da155592c015a19e6d4d9a08` |
| File.jai | `fe8293c4d1e1b4af19a57259b0b9061a3caa55c79e9718860074f52a4adb01e7` |

Read the 2018 article's program and module tests, then follow the pinned chapter links. When checking an example, locate the definition of the called procedure. Exclude helpers declared by the example itself, external bindings presented as native implementations, and versions without provenance. Use the [release comparison](Jai.md#how-to-resolve-a-row) to record a result.
