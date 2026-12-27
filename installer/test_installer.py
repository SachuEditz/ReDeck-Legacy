"""Synthetic fixtures only; no executable or real key data."""
import tempfile
import unittest
from pathlib import Path
from build_installer import validate_bundle, stage_bundle, EXE


class InstallerTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.bundle=self.root/"bundle"
        self.internal=self.bundle/"_internal"
        self.internal.mkdir(parents=True)
        (self.bundle/EXE).write_bytes(b"MZ synthetic test fixture, not executable")
        (self.internal/"runtime.dat").write_bytes(b"fixture")
    def test_valid_bundle(self):
        self.assertEqual(validate_bundle(self.bundle),self.bundle.resolve())
    def test_stage_only_expected_files(self):
        (self.bundle/"unrelated.txt").write_text("not bundled")
        stage=self.root/"stage"
        stage_bundle(self.bundle,stage)
        self.assertEqual({p.name for p in stage.iterdir()},{EXE,"_internal"})
    def test_missing_runtime(self):
        (self.internal/"runtime.dat").unlink()
        with self.assertRaises(ValueError):validate_bundle(self.bundle)
    def test_invalid_executable(self):
        (self.bundle/EXE).write_bytes(b"not PE")
        with self.assertRaises(ValueError):validate_bundle(self.bundle)
    def test_private_files(self):
        for name in ("config_local.json","auth.dpapi","ipod_rsa","private.lrc","companion_settings43.json","pcdeck-spotify344.js"):
            with self.subTest(name=name):
                p=self.internal/name;p.write_text("synthetic placeholder")
                try:
                    with self.assertRaises(ValueError):validate_bundle(self.bundle)
                finally:p.unlink()
    def test_key_marker(self):
        p=self.internal/"fake.pem"
        p.write_bytes(b"-----"+b"BEGIN "+b"PRIVATE KEY"+b"-----\nsynthetic")
        with self.assertRaises(ValueError):validate_bundle(self.bundle)
    def test_symlink(self):
        try:(self.internal/"linked.dat").symlink_to(self.internal/"runtime.dat")
        except OSError:self.skipTest("Windows symlink permission unavailable")
        with self.assertRaises(ValueError):validate_bundle(self.bundle)
