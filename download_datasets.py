#!/usr/bin/env python3
from __future__ import annotations

import argparse
import gzip
import shutil
import sys
import tempfile
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

PIZZA_FILES = {
    "english.txt": "https://pizzachili.dcc.uchile.cl/texts/nlang/english.gz",
    "dna.txt": "https://pizzachili.dcc.uchile.cl/texts/dna/dna.gz",
}

CANTERBURY_RAW = {
    "bible.txt": "https://raw.githubusercontent.com/pfalcon/canterbury-corpus/master/large/bible.txt",
    "e.coli": "https://raw.githubusercontent.com/pfalcon/canterbury-corpus/master/large/e.coli",
    "world192.txt": "https://raw.githubusercontent.com/pfalcon/canterbury-corpus/master/large/world192.txt",
}

CANTERBURY_ZIP = "https://codeload.github.com/pfalcon/canterbury-corpus/zip/refs/heads/master"
ZIP_PREFIX = "canterbury-corpus-master/large/"
USER_AGENT = "Mozilla/5.0 (compatible; inverse-lyndon-benchmark-downloader/1.0)"


def fetch_bytes(url: str, timeout: int = 120) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def fetch_to_path(url: str, dest: Path, timeout: int = 120) -> None:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp, dest.open("wb") as out:
        shutil.copyfileobj(resp, out)


def ensure_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)


def download_pizza(target_dir: Path, force: bool = False) -> None:
    ensure_dir(target_dir)
    for out_name, url in PIZZA_FILES.items():
        out_path = target_dir / out_name
        if out_path.exists() and not force:
            print(f"[skip] {out_path} already exists")
            continue
        print(f"[download] {out_name} from Pizza&Chili")
        data = fetch_bytes(url)
        with tempfile.NamedTemporaryFile(delete=False) as tmp:
            tmp.write(data)
            tmp_path = Path(tmp.name)
        try:
            with gzip.open(tmp_path, "rb") as gz, out_path.open("wb") as out:
                shutil.copyfileobj(gz, out)
        finally:
            tmp_path.unlink(missing_ok=True)
        print(f"[ok] wrote {out_path}")


def try_download_canterbury_raw(target_dir: Path, force: bool = False) -> set[str]:
    ensure_dir(target_dir)
    done: set[str] = set()
    for out_name, url in CANTERBURY_RAW.items():
        out_path = target_dir / out_name
        if out_path.exists() and not force:
            print(f"[skip] {out_path} already exists")
            done.add(out_name)
            continue
        try:
            print(f"[download] {out_name} from Canterbury GitHub mirror")
            fetch_to_path(url, out_path)
            print(f"[ok] wrote {out_path}")
            done.add(out_name)
        except urllib.error.URLError as exc:
            print(f"[warn] raw download failed for {out_name}: {exc}")
            out_path.unlink(missing_ok=True)
    return done


def download_canterbury_zip(target_dir: Path, wanted: set[str], force: bool = False) -> None:
    if not wanted:
        return
    ensure_dir(target_dir)
    print("[download] Canterbury mirror zip archive")
    data = fetch_bytes(CANTERBURY_ZIP)
    with tempfile.NamedTemporaryFile(delete=False) as tmp:
        tmp.write(data)
        zip_path = Path(tmp.name)
    try:
        with zipfile.ZipFile(zip_path) as zf:
            names = set(zf.namelist())
            for name in sorted(wanted):
                out_path = target_dir / name
                if out_path.exists() and not force:
                    print(f"[skip] {out_path} already exists")
                    continue
                member = ZIP_PREFIX + name
                if member not in names:
                    raise FileNotFoundError(f"{member} not found in archive")
                with zf.open(member) as src, out_path.open("wb") as out:
                    shutil.copyfileobj(src, out)
                print(f"[ok] wrote {out_path}")
    finally:
        zip_path.unlink(missing_ok=True)


def download_all(target_dir: Path, force: bool = False) -> None:
    download_pizza(target_dir, force=force)
    raw_done = try_download_canterbury_raw(target_dir, force=force)
    missing = set(CANTERBURY_RAW.keys()) - raw_done
    if missing:
        download_canterbury_zip(target_dir, missing, force=force)


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Download benchmark datasets for the Inverse Lyndon Array experiments.")
    p.add_argument("--outdir", default="datasets", help="Output directory for datasets")
    p.add_argument("--force", action="store_true", help="Redownload and overwrite existing files")
    return p.parse_args()


def main() -> int:
    args = parse_args()
    outdir = Path(args.outdir).resolve()
    try:
        download_all(outdir, force=args.force)
    except Exception as exc:
        print(f"[error] dataset download failed: {exc}", file=sys.stderr)
        return 1

    print("[done] available datasets:")
    for path in sorted(outdir.iterdir()):
        if path.is_file():
            print(f"  {path.name}\t{path.stat().st_size} bytes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
