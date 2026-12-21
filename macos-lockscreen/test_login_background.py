import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("login_background", Path(__file__).with_name("login-background.py"))
background = importlib.util.module_from_spec(spec)
spec.loader.exec_module(background)


class LoginImageTests(unittest.TestCase):
    def test_roundtrip_and_external_change(self):
        image = b"\x89PNG\r\n\x1a\nrendered-test-data"
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cache = root / "cache"
            cache.mkdir()
            target = cache / "lockscreen.png"
            support = root / "support"
            background.install(target, support, image)
            self.assertEqual(target.read_bytes(), image)
            background.restore(target, support)
            self.assertFalse(target.exists())
            target.write_bytes(b"original image")
            background.install(target, support, image)
            background.restore(target, support)
            self.assertEqual(target.read_bytes(), b"original image")
            background.install(target, support, image)
            target.write_bytes(b"explicit user change")
            with self.assertRaises(ValueError):
                background.restore(target, support)
            self.assertEqual(target.read_bytes(), b"explicit user change")

    def test_invalid_input_and_symlink_are_untouched(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target = root / "lockscreen.png"
            with self.assertRaises(ValueError):
                background.install(target, root / "support", b"not PNG")
            original = root / "original"
            original.write_bytes(b"keep")
            target.symlink_to(original)
            with self.assertRaises(ValueError):
                background.install(target, root / "support", b"\x89PNG\r\n\x1a\ndata")
            self.assertEqual(original.read_bytes(), b"keep")


if __name__ == "__main__":
    unittest.main()
