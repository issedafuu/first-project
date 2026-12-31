"""Reproducible staging and checks for the Windows x64 release. Python 3.9+."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = "NovelEngine-0.12.0-Windows-x64"
VERSION = "4.8.stable"
FILES = ["NovelEngine.exe", "NovelEngine.pck", "GODOT-NOTICES.txt", "START.txt"]


def run(cmd, cwd, required=""):
    result = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            encoding="utf-8", errors="replace", timeout=180)
    log = result.stdout
    if result.returncode or "ERROR:" in log or required not in log:
        print(log[-6000:])
        raise RuntimeError(f"Failed {cmd[0]} (status {result.returncode}). Expected {required}")
    if required:
        print(required)


def stage(folder):
    files = ["demo.json", "main.tscn", "main.gd", "story.gd", "storage.gd",
             "validate.gd", "project.godot", "export_presets.cfg", "tools/bake.gd"]
    for subdir in ["editor", "reader", "visual", "sound"]:
        for p in (ROOT / subdir).iterdir():
            if p.suffix in {".tscn", ".gd"} and p.stem != "standalone":
                files.append(p.relative_to(ROOT).as_posix())
    for name in files:
        dest = folder / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        source = ROOT / name
        if source.is_symlink() or ROOT not in source.resolve().parents:
            raise ValueError(f"Unexpected link {name}")
        shutil.copyfile(source, dest)
    return files


def verify_files(folder, files):
    with (folder / FILES[0]).open("rb") as f:
        if f.read(2) != b"MZ":
            raise ValueError("Missing executable header")
        f.seek(60)
        f.seek(struct.unpack("<I", f.read(4))[0])
        if f.read(6) != b"PE\0\0\x64\x86":
            raise ValueError("Expected Windows AMD64")
    with (folder / FILES[1]).open("rb") as f:
        def u32():
            return struct.unpack("<I", f.read(4))[0]
        if f.read(4) != b"GDPC" or u32() != 4:
            raise ValueError("Expected Godot pack v4")
        f.seek(32)
        f.seek(struct.unpack("<Q", f.read(8))[0])
        names = set()
        for _ in range(u32()):
            names.add(f.read(u32()).rstrip(b"\0").decode())
            f.read(36)
    expected = {"demo.json", "project.binary", ".godot/uid_cache.bin",
                ".godot/global_script_class_cache.cfg"}
    for src in files:
        if src.endswith(".gd") and not src.startswith("tools/"):
            expected.update([src+"c", src+".remap"])
        if src.endswith(".tscn"):
            expected.add(src+".remap")
    expected.update("prepared/"+name+".res" for name in
                    "station empty canopy window lev valley rails wind buzz cloth".split())
    scenes = {n for n in names if n.startswith(".godot/exported/") and n.endswith(".scn")}
    if len(scenes) != 2 or names != expected | scenes:
        raise ValueError(f"Unexpected PCK manifest: {names ^ (expected | scenes)}")
    print(f"Verified AMD64 EXE and {len(names)} pack entries")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--linux-template", type=Path)
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot or not subprocess.check_output([godot, "--version"], text=True).startswith(VERSION+"."):
        raise RuntimeError("Need Godot 4.8 stable")
    output = ROOT / "build"
    output.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)/"project"
        dist = Path(temp)/"dist"
        dist.mkdir()
        files = stage(folder)
        run([godot, "--headless", "-s", "tools/bake.gd"], folder, "Verified all built-in art and sound.")
        (folder/"tools/bake.gd").unlink()
        shutil.move(str(folder/FILES[2]), str(dist/FILES[2]))
        run([godot, "--headless", "--import"], folder)
        run([godot, "--headless", "--export-release", "Windows Desktop", str(dist/FILES[0])], folder)
        verify_files(dist, files)
        shutil.copyfile(ROOT/"docs/START.txt", dist/FILES[3])
        if os.name == "nt":
            run([str(dist/FILES[0]), "--headless", "--", "--verify-build"], dist, "RELEASE_OK Windows")
        elif args.linux_template:
            runner = dist/"NovelEngine"
            shutil.copy(args.linux_template, runner)
            run([str(runner), "--headless", "--", "--verify-build"], dist, "RELEASE_OK Linux")
        else:
            print("Native launch skipped on " + sys.platform)
        destination = output/(PACKAGE+".zip")
        with zipfile.ZipFile(destination, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for name in FILES:
                archive.write(dist/name, PACKAGE+"/"+name)
        with zipfile.ZipFile(destination) as archive:
            if archive.testzip() is not None or len(archive.namelist()) != len(FILES):
                raise ValueError("Corrupt archive")
        print(destination.name, destination.stat().st_size, hashlib.sha256(destination.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
