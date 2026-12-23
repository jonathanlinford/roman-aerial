"""Exercise the downloader with a tiny movie and a simulated release server."""
import hashlib
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import download as app


class DownloadTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.movie = self.root / "Renderer" / "Roman-30.mov"
        self.movie.parent.mkdir()
        self.blob = bytes(range(83))
        self.parts = {f"Roman-30.mov.part{i+1:02d}": self.blob[j:j+32]
                      for i, j in enumerate(range(0, len(self.blob), 32))}
        self.manifest = self.root / "SHA256SUMS"
        manifest = {**self.parts, self.movie.name: self.blob}
        self.manifest.write_text("".join(f"{hashlib.sha256(value).hexdigest()}  {name}\n"
                                         for name, value in manifest.items()))
        (self.root / "movie-size.txt").write_text(str(len(self.blob)))
        self.calls = []
        self.pause_at = None
        self.corrupt = False
        paths = patch.multiple(app, ROOT=self.root, MOVIE=self.movie, MANIFEST=self.manifest, CHUNK=32)
        paths.start()
        self.addCleanup(paths.stop)
        transport = patch.object(app.subprocess, "run", self.transfer)
        transport.start()
        self.addCleanup(transport.stop)

    def transfer(self, argv):
        self.assertEqual(argv[0], "curl")
        self.assertEqual(argv[argv.index("--continue-at") + 1], "-")
        path = Path(argv[argv.index("--output") + 1])
        self.assertEqual(argv[-1], app.RELEASE + path.name)
        offset = path.stat().st_size if path.exists() else 0
        self.calls.append((path.name, offset))
        data = self.parts[path.name][offset:]
        with path.open("ab") as f:
            if path.name == self.pause_at:
                f.write(data[:8])
                raise KeyboardInterrupt
            f.write(b"?" * len(data) if self.corrupt else data)
        return subprocess.CompletedProcess(argv, 0)

    def test_resume(self):
        self.pause_at = "Roman-30.mov.part02"
        with self.assertRaises(KeyboardInterrupt):
            app.download()
        self.assertFalse(self.movie.exists())
        self.pause_at = None
        app.download()
        self.assertEqual(self.calls[2], ("Roman-30.mov.part02", 8))
        self.assertEqual(len(self.calls), 4)
        self.assertEqual(self.movie.read_bytes(), self.blob)
        app.download()
        self.assertEqual(len(self.calls), 4)

    def test_bad_part(self):
        self.corrupt = True
        with self.assertRaises(SystemExit):
            app.download()
        self.assertFalse(self.movie.exists())
        self.corrupt = False
        app.download()
        self.assertEqual(self.movie.read_bytes(), self.blob)

    def test_bad_final_checksum(self):
        self.manifest.write_text(self.manifest.read_text().replace(
            hashlib.sha256(self.blob).hexdigest(), "0" * 64))
        with self.assertRaises(SystemExit):
            app.download()
        self.assertFalse(self.movie.exists())

    def test_preserve_existing(self):
        self.movie.write_bytes(b"keep")
        with self.assertRaises(SystemExit):
            app.download()
        self.assertEqual(self.movie.read_bytes(), b"keep")
        self.assertEqual(self.calls, [])


if __name__ == "__main__":
    unittest.main()
