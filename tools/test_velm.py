"""Continuity tests. Run from a clean checkout without a generator."""
import hashlib
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT / "assets/story_projects/velm"))
import look


class Velm(unittest.TestCase):
    def run_cli(self, *args, ok=True):
        proc = subprocess.run([sys.executable, "-X", "utf8", "tools/context.py", "--velm", *args],
                              encoding="utf-8", cwd=ROOT, capture_output=True)
        self.assertEqual(proc.returncode == 0, ok, proc.stdout+proc.stderr)
        return proc.stdout+proc.stderr

    def test_auto(self):
        for key, primary in [("jump","jump"),("till","till")]:
            result = self.run_cli(key)
            files = [Path(s[3:]).name for s in result.splitlines()[:5]]
            self.assertEqual(files[:3],["city.png","tram.png","station.png"])
            self.assertEqual(files[3],primary+".png")
            self.assertCountEqual(files[3:],["jump.png","till.png"])
            self.assertIn("Мартин Вебер",result)
            self.assertIn("Ида, 8" if key=="jump" else "Феликс Керн",result)
            self.assertNotIn("Второй зритель",result)

    def test_next(self):
        with tempfile.TemporaryDirectory() as tmp:
            out=Path(tmp)/"Пример"
            args=["park","--style","wide","--light","city","--cast","ida","martin",
                  "--board","assets/story_projects/velm/style/v1/jump.png","--pack",str(out)]
            self.run_cli(*args)
            self.assertTrue((out/"01-city.png").is_file())
            self.assertTrue((out/"06-flat.png").is_file())
            self.assertNotEqual((out/"04-jump.png").read_bytes(),(out/"07-jump.png").read_bytes())
            text=(out/"PROMPT.txt").read_text(encoding="utf-8")
            self.assertIn("Общий план",text)
            self.assertIn("Белый город",text)
            self.assertIn("энциклопедию моллюсков",text)
            self.assertNotIn("Феликс Керн, 31",text)
            self.run_cli(*args,ok=False)
        self.run_cli("no_such_key",ok=False)
        self.run_cli("park","--cast","unknown",ok=False)
        self.run_cli("park","--board","does-not-exist.png",ok=False)

    def test_originals(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("style/v1","demo/art","studio/art"):
                shutil.copytree(look.BASE/name, root/name)
            data = look.verified(root,studio=True,layout=True)
            self.assertEqual(set(data["approved"]),{"jump","till"})
            for file in ("demo/art/till.png","studio/art/jump.png","style/v1/jump.png","style/v1/manifest.json"):
                path = root/file
                raw = path.read_bytes()
                path.write_bytes(raw + b"bad")
                with self.assertRaisesRegex(ValueError,"Изменён"):
                    look.verified(root,studio=True,layout=True)
                path.write_bytes(raw)
            (root/"demo/art/jump.png").unlink()
            with self.assertRaisesRegex(ValueError,"Нет исходного"):
                look.verified(root)

    def test_patches(self):
        for role, boxes in (("martin",["412,83,133,98","553,275,37,44","583,284,54,50"]),
                            ("felix",["-","1148,239,60,55","1108,255,48,59"])):
            result=subprocess.run(["godot","--headless","-s","tools/check_ink_style.gd","--",
                                   "assets/story_projects/velm/demo/art/till.png",*boxes,"--velm",role],
                                  cwd=ROOT,encoding="utf-8",capture_output=True,timeout=25)
            self.assertEqual(result.returncode,0,result.stderr)
            self.assertEqual(result.stdout.count("разница +0.0"),2 if role=="felix" else 3,result.stdout)

    def test_camera(self):
        source=look.verified()
        graph=json.loads((look.BASE/"demo/story.json").read_text(encoding="utf8"))
        for k,shot in source["approved"].items():
            self.assertEqual(graph[k]["shot"]["motion"]["camera"],shot["camera"])
            data=(look.BASE/"demo/art"/(k+".png")).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(),shot["sha256"])
            self.assertEqual([int.from_bytes(data[i:i+4],"big") for i in (16,20)],shot["size"])


if __name__=="__main__":
    unittest.main()
