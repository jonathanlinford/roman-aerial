"""Resume a Roman Aerial download. Requires Python 3.9+ and curl."""
import fcntl
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
RELEASE = "https://github.com/jonathanlinford/roman-aerial/releases/download/v1.0.0/"
MOVIE = ROOT / "Renderer" / "Roman-30.mov"
MANIFEST = ROOT / "SHA256SUMS"
CHUNK = 1024 * 1024 * 1024
BLOCK = 4 * 1024 * 1024


def digest(stream, size):
    sha = hashlib.sha256()
    while size:
        data = stream.read(min(BLOCK, size))
        if not data:
            raise SystemExit("Unexpected end of file.")
        sha.update(data)
        size -= len(data)
    return sha.hexdigest()


def valid(path, expected):
    if not path.is_file():
        return False
    with path.open("rb") as stream:
        return digest(stream, path.stat().st_size) == expected


def fetch(path, size, expected):
    if path.exists() and path.stat().st_size >= size:
        if path.stat().st_size == size and valid(path, expected):
            return
        path.unlink()
    for attempt in range(4):
        result = subprocess.run([
            "curl", "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
            "--connect-timeout", "30", "--speed-limit", "1024", "--speed-time", "90",
            "--progress-bar", "--continue-at", "-", "--output", str(path),
            RELEASE + path.name,
        ])
        if result.returncode == 0 and path.stat().st_size == size and valid(path, expected):
            return
        if result.returncode in (0, 33) or (path.exists() and path.stat().st_size >= size):
            path.unlink(missing_ok=True)
        print("That part didn’t finish or didn’t match the checksum.", flush=True)
    raise SystemExit("Run Download.command again to pick up where you left off.")


def download():
    checks = dict(line.split()[::-1] for line in MANIFEST.read_text().splitlines() if line.strip())
    whole = checks.pop(MOVIE.name)
    total = int((ROOT / "movie-size.txt").read_text().strip())
    if MOVIE.exists():
        if MOVIE.stat().st_size == total and valid(MOVIE, whole):
            print("Already downloaded and verified:", MOVIE)
            return
        raise SystemExit("A different Roman-30.mov exists. Move it first to preserve it.")

    work = ROOT / "downloads"
    work.mkdir(exist_ok=True)
    partial = work / "Roman-30.mov.partial"
    with partial.open("a+b") as out:
        try:
            fcntl.flock(out, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("A download is already running.")
        for i, offset in enumerate(range(0, total, CHUNK), start=1):
            name = f"Roman-30.mov.part{i:02d}"
            expected = checks[name]
            size = min(CHUNK, total - offset)
            part = work / name
            out.seek(offset)
            if partial.stat().st_size >= offset + size and digest(out, size) == expected:
                print(f"Part {i}/{len(checks)} already verified.", flush=True)
                part.unlink(missing_ok=True)
                continue
            out.truncate(offset)
            if shutil.disk_usage(work).free < total - offset + size:
                raise SystemExit("Free up some space, then run Download.command again.")
            print(f"Downloading part {i}/{len(checks)}", flush=True)
            fetch(part, size, expected)
            with part.open("rb") as src:
                shutil.copyfileobj(src, out, BLOCK)
            out.flush()
            os.fsync(out.fileno())
            part.unlink()
        out.truncate(total)
        out.seek(0)
        if digest(out, total) != whole:
            raise SystemExit("The movie didn’t match the checksum. Run Download.command again to check the parts.")
        # Publish without overwriting a file created during the download.
        os.link(partial, MOVIE)
        partial.unlink()
    print("Verified movie:", MOVIE)
    print("Open it in QuickTime, or run Install.command to use it as your wallpaper.")


if __name__ == "__main__":
    try:
        download()
    except KeyboardInterrupt:
        sys.exit("Paused. Run Download.command again to pick up where you left off.")
