"""Reproducible staging and checks for the Windows x64 release. Python 3.9+."""
import argparse
import hashlib
import json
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


def stage(folder, player=False):
    files = ["demo.json", "main.tscn", "main.gd", "story.gd", "storage.gd",
             "validate.gd", "project.godot", "export_presets.cfg", "tools/bake.gd"]
    if player:
        files = [f for f in files if f not in {"demo.json", "main.tscn", "main.gd"}]
    for subdir in ["reader", "visual", "sound"] + ([] if player else ["editor"]):
        for p in (ROOT / subdir).iterdir():
            if p.stem == ("diagnostic" if player else "standalone"):
                continue
            if p.suffix in {".tscn", ".gd"}:
                files.append(p.relative_to(ROOT).as_posix())
    if not player:
        if __package__:
            from .ink_style import verified
        else:
            from ink_style import verified
        style = verified(ROOT / "art/ink_v1")
        files.append("art/ink_v1/style.json")
        files.extend("art/ink_v1/" + ref["file"] for ref in style["references"])
    for name in files:
        dest = folder / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        source = ROOT / name
        if source.is_symlink() or ROOT not in source.resolve().parents:
            raise ValueError(f"Unexpected link {name}")
        shutil.copyfile(source, dest)
        if name.endswith(".png"):
            # Attach the original bytes from the pack, never a recompressed texture.
            Path(str(dest)+".import").write_text('[remap]\n\nimporter="keep"\n', encoding="utf8")
    if not player:
        preset = folder/"export_presets.cfg"
        settings = preset.read_text(encoding="utf8").replace('include_filter="demo.json"',
            'include_filter="demo.json,art/ink_v1/*.png,art/ink_v1/style.json"')
        preset.write_text(settings, encoding="utf8")
    if player:
        project = folder/"project.godot"
        settings = project.read_text(encoding="utf8").replace("res://main.tscn", "res://reader/standalone.tscn")
        project.write_text(settings, encoding="utf8")
    return files


def verify_files(folder, files, name="NovelEngine"):
    with (folder / (name+".exe")).open("rb") as f:
        if f.read(2) != b"MZ":
            raise ValueError("Missing executable header")
        f.seek(60)
        f.seek(struct.unpack("<I", f.read(4))[0])
        if f.read(6) != b"PE\0\0\x64\x86":
            raise ValueError("Expected Windows AMD64")
    with (folder / (name+".pck")).open("rb") as f:
        def u32():
            return struct.unpack("<I", f.read(4))[0]
        if f.read(4) != b"GDPC" or u32() != 4:
            raise ValueError("Expected Godot pack v4")
        f.seek(32)
        f.seek(struct.unpack("<Q", f.read(8))[0])
        names = set()
        for _ in range(u32()):
            path = f.read(u32()).rstrip(b"\0").decode()
            if path in names:
                raise ValueError(f"Duplicate PCK entry {path}")
            names.add(path)
            f.read(36)
    expected = {"project.binary", ".godot/uid_cache.bin",
                ".godot/global_script_class_cache.cfg"}
    if "demo.json" in files:
        expected.add("demo.json")
        expected.update(src for src in files if src.startswith("art/ink_v1/"))
    for src in files:
        if src.endswith(".gd") and not src.startswith("tools/"):
            expected.update([src+"c", src+".remap"])
        if src.endswith(".tscn"):
            expected.add(src+".remap")
    expected.update("prepared/"+name+".res" for name in
                    "station empty canopy window lev valley rails wind buzz cloth".split())
    scenes = {n for n in names if n.startswith(".godot/exported/") and n.endswith(".scn")}
    if name == "Player" and any(n.startswith("editor/") or n == "demo.json" for n in names):
        raise ValueError("Authoring files in player")
    if len(scenes) != sum(f.endswith(".tscn") for f in files) or names != expected | scenes:
        raise ValueError(f"Unexpected PCK manifest: {names ^ (expected | scenes)}")
    print(f"Verified AMD64 EXE and {len(names)} pack entries")


def build(args, godot, temp, dist, player):
    name = "Player" if player else "NovelEngine"
    folder = temp/name
    dist.mkdir()
    files = stage(folder, player)
    run([godot, "--headless", "-s", "tools/bake.gd"], folder, "Verified all built-in art and sound.")
    (folder/"tools/bake.gd").unlink()
    shutil.move(str(folder/FILES[2]), str(dist/FILES[2]))
    run([godot, "--headless", "--import"], folder)
    run([godot, "--headless", "--export-release", "Windows Desktop", str(dist/(name+".exe"))], folder)
    verify_files(dist, files, name)
    if player:
        # Temporary neutral fixture. It must not be distributed with the template.
        novel = dist/"novel"
        novel.mkdir()
        (novel/"project.json").write_text(json.dumps({"id": "0"*32, "version": 1, "title": "Check"}))
        (novel/"story.json").write_text(json.dumps({
            "start": {"text": "1", "shot": {"back": "empty"}, "audio": {"bed": {"clip": "wind"}},
                      "choices": [{"label": "Next", "id": "next", "to": "end"}]},
            "end": {"text": "2"}
        }))
    else:
        shutil.copyfile(ROOT/"docs/START.txt", dist/FILES[3])
    if player or not args.with_player:
        exercise(args, dist, name)
    if player:
        shutil.rmtree(novel)
        return ["Player.exe", "Player.pck", FILES[2]]
    return FILES.copy()


def exercise(args, dist, name, *extra):
    marker = "PLAYER_OK " if name == "Player" else "RELEASE_OK "
    if os.name == "nt":
        runner = dist/(name+".exe")
        marker += "Windows"
    elif args.linux_template:
        runner = dist/name
        shutil.copy(args.linux_template, runner)
        runner.chmod(0o755)
        marker += "Linux"
    else:
        print("Native launch skipped on " + sys.platform)
        return False
    run([str(runner), "--headless", "--", "--verify-build", *extra], dist, marker)
    if os.name != "nt":
        runner.unlink()
    return True


def exercise_publication(args, dist, template_files):
    if not exercise(args, dist, "NovelEngine", "--verify-publish"):
        return
    probe = dist/"publish-check"
    (game,) = probe.glob("Novel-*")
    expected = set(template_files) | {"novel/project.json", "novel/story.json",
                                      "novel/art/sheet.png", "novel/audio/test.wav"}
    actual = {p.relative_to(game).as_posix() for p in game.rglob("*") if p.is_file()}
    if expected != actual:
        raise ValueError(f"Unexpected publication contents: {actual ^ expected}")
    for path in template_files:
        if digest(game/path) != digest(dist/"player"/path):
            raise ValueError(f"Template copy differs: {path}")
    story = json.loads((game/"novel/story.json").read_text(encoding="utf8"))
    if "title" in story["start"] or "pos" in story["start"]:
        raise ValueError("Editor metadata in published story")
    exercise(args, game, "Player")
    shutil.rmtree(probe)
    print("Verified end-to-end Studio publication")


def digest(path):
    result = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024*1024), b""):
            result.update(chunk)
    return result.hexdigest()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--linux-template", type=Path)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--player", action="store_true", help="build the runtime template only")
    modes.add_argument("--with-player", action="store_true", help="bundle runtime template in editor ZIP")
    args = parser.parse_args()
    godot = shutil.which(args.godot)
    if not godot or not subprocess.check_output([godot, "--version"], text=True).startswith(VERSION+"."):
        raise RuntimeError("Need Godot 4.8 stable")
    output = ROOT / "build"
    output.mkdir(exist_ok=True)
    package = "player" if args.player else PACKAGE
    suffix = "-Studio" if args.with_player else ""
    with tempfile.TemporaryDirectory() as temp:
        temp = Path(temp)
        dist = temp/"dist"
        files = build(args, godot, temp, dist, args.player)
        if args.with_player:
            template_files = build(args, godot, temp, dist/"player", True)
            files.extend("player/"+f for f in template_files)
            exercise_publication(args, dist, template_files)
        destination = output/(package+suffix+".zip")
        staging = destination.with_suffix(".zip.tmp")
        with zipfile.ZipFile(staging, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
            for name in files:
                archive.write(dist/name, package+"/"+name)
        with zipfile.ZipFile(staging) as archive:
            if archive.testzip() is not None or archive.namelist() != [package+"/"+f for f in files]:
                raise ValueError("Corrupt archive")
        staging.replace(destination)
        print(destination.name, destination.stat().st_size, digest(destination))


if __name__ == "__main__":
    main()
