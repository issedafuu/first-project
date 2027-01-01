"""Small CLI regressions for the art handoff. No Godot or network required."""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ArtPlan(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name in ("tools/context.py", "docs/ART_PLAN.md", "WORK_CHECKPOINT.md"):
            (self.root / name).parent.mkdir(exist_ok=True)
            shutil.copyfile(ROOT / name, self.root / name)
        self.cursor = self.root / "WORK_CHECKPOINT.md"
        self.plan = self.root / "docs/ART_PLAN.md"

    def query(self, *args, status=0):
        proc = subprocess.run([sys.executable, "-X", "utf8", "tools/context.py", "--art", *args],
                              cwd=self.root, encoding="utf8", capture_output=True)
        self.assertEqual(proc.returncode, status, proc.stderr)
        self.assertFalse((self.root / "CONTEXT.md").exists())
        return proc.stdout

    def test_one_card_or_index(self):
        catalogue = self.query("list").splitlines()[1:]
        self.assertEqual([line.split()[0] for line in catalogue],
                         [f"A{i:02}" for i in range(1, 21)])
        text = self.query()
        self.assertIn(self.cursor.read_text(encoding="utf8").strip(), text)
        self.cursor.write_text("Текущая карточка — A04\n", encoding="utf8")
        current = self.query()
        self.assertIn(catalogue[3], current)
        self.assertNotIn(catalogue[4], current)
        self.assertIn("Общие правила", current)
        self.assertIn(catalogue[0], self.query("a01"))
        self.cursor.write_text("Текущая карточка — DONE\n", encoding="utf8")
        self.assertNotIn(catalogue[0], self.query())

    def test_no_reset_or_accidental_verification(self):
        self.query("A00", status=2)
        self.query("--verify", status=2)
        self.cursor.write_text("", encoding="utf8")
        self.query(status=2)
        self.cursor.write_text("Текущая карточка — A01\n" * 2, encoding="utf8")
        self.query(status=2)
        with self.plan.open("a", encoding="utf8") as file:
            file.write("\n## A01 · duplicate\n")
        self.query("list", status=2)

    def test_card_paths_and_focus(self):
        source = self.plan.read_text(encoding="utf8")
        cli = (ROOT / "tools/context.py").read_text(encoding="utf8")
        for card in re.split("^## A[0-9]{2} · ", source, flags=re.MULTILINE)[1:]:
            self.assertIn("Готово, когда", card)
            paths = re.findall(r"`(?:python )?([\w./]+\.(?:gd|md|py))`", card)
            self.assertTrue(paths, card[:60])
            for path in paths:
                self.assertTrue((ROOT / path).is_file(), path)
            topics = re.findall(r"`--focus (\w+)`", card)
            self.assertTrue(topics, card[:60])
            for topic in topics:
                self.assertIn(f'"{topic}": (', cli)


if __name__ == "__main__":
    unittest.main()
