# Verify saved meshes on Windows

Follow the [Jacket and MSVC setup](../../README.md#build-the-standalone-consumer) and the
[graphics setup](../../README.md#set-up-window-and-graphics-tools) in the same PowerShell.
Run the [fixture](../fixtures/mesh_files.jai) from the project root in PowerShell. It needs
no window. It compiles the source that `export_mesh_as_code` writes.

```powershell
$output = New-Item -ItemType Directory -Force "verification/runs/mesh-files/$(Get-Date -Format yyyyMMdd-HHmmss)"
foreach ($backend in 'vulkan', 'd3d12') {
    jaic verification/fixtures/mesh_files.jai -import_dir modules -exe build/mesh_files.exe - "mrkn_backend=$backend"
    if ($LASTEXITCODE) { throw "The mesh file fixture build failed for $backend" }
    .\build\mesh_files.exe $output.FullName
    if ($LASTEXITCODE) { throw "The mesh file check failed for $backend" }
}
```

Expect one line per group of checks and then `PASS mesh files`. The program exits with code
`0` on success. The first mismatch prints `FAIL` with the values and exits with code `1`.

| Case | Expected |
| --- | --- |
| A mesh with all nine arrays as Jai code | The compiled constant has the same counts and every array bit for bit. Among the numbers are the smallest and the largest `float32` and a negative zero. |
| A square with and without `texcoords` and `normals`, and a mesh without `indices` | The faces `1/1/1`, `1//1`, `1/1` and `1`, counted from 1 |
| Positions in an OBJ | Read back bit for bit |
| Texture coordinates 0, 0.25 and 3 | `1`, `0.75` and `-2`, because an OBJ counts from the bottom |
| Three meshes saved and loaded by the [OBJ reader](obj.md) | The same corners in the same triangles |
| Missing arrays, wrong counts, a wrong index, numbers that are not finite | The errors of `upload_mesh`, and no file |
| Other endings, no ending, an empty name, a missing folder | An error with the name, and no file |
| A refused mesh for an existing file | The old file is unchanged |
| All of it a second time | No memory is left behind |

The picture `exported-meshes` of the [model checks](models-3d.md) shows an uploaded mesh and
a generated one before and after they were saved, on each renderer. The
[guide](../../modules/mrknlib/models.md#save-a-mesh) defines the calls.
