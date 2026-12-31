"""Validate the texture comparison and its negative control with generated images only."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import windows


def run(folder, profile):
    env = dict(os.environ, XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile),
               XDG_CACHE_HOME=str(profile), APPDATA=str(profile), LOCALAPPDATA=str(profile))
    return subprocess.run(["godot", "--headless", "-s", "tools/texture_bench.gd"], cwd=folder,
                          env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          encoding="utf8", timeout=90)


def records(result):
    return [json.loads(s[9:]) for s in result.stdout.splitlines() if s.startswith("TEXTURES ")]


def main():
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)/"project"
        windows.stage(folder)
        shutil.copyfile(windows.ROOT/"tools/texture_bench.gd", folder/"tools/texture_bench.gd")
        # Keep identical pixels, resident-byte accounting and layer IDs; discard hit texture only.
        picture = folder/"visual/picture.gd"
        original = picture.read_text(encoding="utf8")
        hit = "cache[id] = old.texture"
        assert original.count(hit) == 1
        picture.write_text(original.replace(hit, "pass"), encoding="utf8")
        bad = run(folder, Path(tmp)/"negative")
        assert bad.returncode != 0 and not records(bad) and "Texture reuse mismatch" in bad.stdout, bad.stdout[-1600:]
        picture.write_text(original, encoding="utf8")
        good = run(folder, Path(tmp)/"positive")
        assert good.returncode == 0 and "ERROR:" not in good.stdout, good.stdout[-1600:]
        rows = records(good)
        assert [r["budget_mib"] for r in rows] == [0,16,16,0], rows
        assert [r["warm_reuses"] for r in rows] == [0,24,24,0], rows
        assert [r["retained"] for r in rows] == [0,16588800,16588800,0], rows
        print("PASS texture benchmark: 0/24/24/0 warm reuses; disabled hit rejected")


if __name__ == "__main__":
    main()
