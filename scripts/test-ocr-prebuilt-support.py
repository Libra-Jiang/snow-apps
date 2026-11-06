import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(sys.platform == "darwin", "macOS runtime selection")
class PrebuiltOcr(unittest.TestCase):
    def configure(self, *, digest=None, version="1.2.1", protocol=7, architecture="aarch64"):
        with tempfile.TemporaryDirectory(prefix="snow-ocr-prebuilt-") as directory:
            root = Path(directory)
            worker = root / "snow-ocr-process"
            worker.write_text(
                "#!/bin/sh\n"
                f"printf '%s\\n' 'snow-ocr-process {version} macos-{architecture} protocol {protocol}'\n"
            )
            worker.chmod(0o755)
            source = root / "crates/snow-ocr-process"
            (source / "src").mkdir(parents=True)
            (source / "Cargo.toml").write_text('version = "1.2.1"\n')
            (source / "src/protocol.rs").write_text("pub const VERSION: u16 = 7;\n")
            sha = digest or hashlib.sha256(worker.read_bytes()).hexdigest()
            (root / "CMakeLists.txt").write_text(
                "cmake_minimum_required(VERSION 4.2)\n"
                "project(ocr_prebuilt_fixture LANGUAGES NONE)\n"
                "set(CMAKE_OSX_ARCHITECTURES arm64)\n"
                f'set(SNOW_SHOT_CAPTURE_CRATES_DIR "{root.as_posix()}")\n'
                f'include("{(ROOT / "cmake/SnowOcrPrebuilt.cmake").as_posix()}")\n'
                f'snow_shot_import_prebuilt_ocr(ocr "{worker.as_posix()}" "{sha}")\n'
                "get_target_property(location ocr IMPORTED_LOCATION)\n"
                f'file(WRITE "{(root / "selected.txt").as_posix()}" "${{location}}")\n'
            )
            result = subprocess.run(
                ["cmake", "-S", str(root), "-B", str(root / "build")],
                capture_output=True,
                text=True,
            )
            selected = (root / "selected.txt").read_text() if (root / "selected.txt").exists() else None
            return result, selected, str(worker)

    def test_matching_runtime_is_selected(self):
        result, selected, worker = self.configure()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(selected, worker)

    def test_wrong_hash_is_rejected(self):
        result, selected, _ = self.configure(digest="0" * 64)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SHA-256 does not match", result.stderr)
        self.assertIsNone(selected)

    def test_incompatible_runtime_is_rejected(self):
        for override in ({"version": "1.2.0"}, {"protocol": 6}, {"architecture": "x86_64"}):
            with self.subTest(override=override):
                result, selected, _ = self.configure(**override)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("does not match", result.stderr)
                self.assertIsNone(selected)


if __name__ == "__main__":
    unittest.main()
