"""Build and smoke test an independent Godot source project. No author data."""
from pathlib import Path
import argparse
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = (
    "storage", "editor/face", "editor/multiview", "editor/skin", "editor/blocking", "editor/face_canvas", "editor/pocherk", "editor/pocherk_book",
    "editor/pocherk_session", "editor/pocherk_portable", "editor/pocherk_dialog", "editor/pocherk_review", "tools/pocherk", "tools/pocherk_lab",
)
PROJECT = """config_version=5
[application]
config/name="Pocherk"
config/version="0.2.0"
run/main_scene="res://tools/pocherk_lab.tscn"
[display]
window/size/viewport_width=1100
window/size/viewport_height=640
window/stretch/mode="canvas_items"
[rendering]
renderer/rendering_method="gl_compatibility"
environment/defaults/default_clear_color=Color(0.055,0.08,0.12,1)
"""


def stage(folder):
    folder.mkdir(parents=True)
    (folder / "project.godot").write_text(PROJECT, encoding="utf-8")
    (folder / "README.md").write_bytes((ROOT / "docs/POCHERK.md").read_bytes())
    for name in SCRIPTS:
        script = folder / (name + ".gd")
        script.parent.mkdir(exist_ok=True)
        for suffix in ("", ".uid"):
            relative = name + ".gd" + suffix
            shutil.copyfile(ROOT / relative, folder / relative)
    scene = "tools/pocherk_lab.tscn"
    shutil.copyfile(ROOT / scene, folder / scene)


def smoke(folder):
    tests = []
    for test, marker in [("test_pocherk.gd", "PASS pocherk core"),
                         ("test_pocherk_lab.gd", "PASS pocherk lab"),
                         ("test_pocherk_frames.gd", "PASS pocherk frames"),
                         ("test_pocherk_owner.gd", "PASS pocherk owner"),
                         ("test_pocherk_visibility.gd", "PASS pocherk visibility"),
                         ("test_pocherk_portable.gd", "PASS pocherk portable"),
                         (None, "Godot Engine")]:
        args = ["godot", "--headless"]
        if test:
            shutil.copyfile(ROOT / test, folder / test)
            args.extend(["-s", test])
            tests.append(folder / test)
        else:
            args.append("--quit")
        result = subprocess.run(args, cwd=folder, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, encoding="utf-8", timeout=45)
        if result.returncode or marker not in result.stdout or "ERROR:" in result.stdout or "leaked at exit" in result.stdout:
            raise RuntimeError(result.stdout)
        print(marker)
    for script in tests:
        script.unlink()


def archive(folder, target):
    with zipfile.ZipFile(target, "x", compression=zipfile.ZIP_DEFLATED) as out:
        for path in sorted(folder.rglob("*")):
            name = path.relative_to(folder)
            if path.is_file() and ".godot" not in name.parts:
                out.write(path, "Pocherk/" + name.as_posix())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / "Pocherk"
        stage(project)
        smoke(project)
        archive(project, args.destination)
