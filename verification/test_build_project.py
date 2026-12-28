import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.name == "nt", "the build script runs on Windows")
class FailedVulkanBuildTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        self.system = Path(os.environ["SystemRoot"], "System32")
        program_that_always_fails = self.system / "where.exe"
        shutil.copy(program_that_always_fails, self.folder / "jaic.exe")
        (self.folder / "main.jai").write_text("main :: () {}\n")

    def failed_build(self, libraries):
        environment = {name: value for name, value in os.environ.items() if name.upper() not in ("PATH", "LIB", "VULKAN_SDK")}
        environment |= {"PATH": f"{self.folder};{self.system}", "LIB": str(libraries)}
        build = subprocess.run(
            [self.system / "WindowsPowerShell/v1.0/powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass",
             "-File", ROOT / "tools/build-project.ps1", "-Source", "main.jai", "-OutputDirectory", "out"],
            cwd=self.folder, env=environment, capture_output=True, text=True,
        )
        self.assertNotEqual(build.returncode, 0)
        self.assertIn("build failed", " ".join(build.stderr.split()))
        return build.stderr

    def test_names_the_sdk_variable_when_the_vulkan_library_is_missing(self):
        self.assertIn("VULKAN_SDK", self.failed_build(self.folder))

    def test_does_not_blame_the_sdk_when_the_vulkan_library_is_there(self):
        (self.folder / "vulkan.lib").touch()
        self.assertNotIn("VULKAN_SDK", self.failed_build(self.folder))


if __name__ == "__main__":
    unittest.main()
