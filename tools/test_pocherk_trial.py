"""Synthetic byte-level trial fixtures; no real images, no external packages."""
from pathlib import Path
import json
import tempfile
import unittest
import pocherk_trial as trial


class TrialTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.base = b"Same roles and pose\n"
        (self.root / "base.txt").write_bytes(self.base)
        self.refs = []
        for i in range(4):
            p = self.root / f"ref{i}.png"
            p.write_bytes(f"fixture-{i}".encode())
            self.refs.append(p)
        self.manifest = {"arms": {}}
        for arm, extra in zip(trial.ARMS, (b"", b"+ measurements", b"+ crops")):
            folder = self.root / "arms" / arm
            folder.mkdir(parents=True)
            prompt = folder / "prompt.txt"
            prompt.write_bytes(self.base + extra)
            refs = self.refs if arm == "C" else self.refs[:2]
            (folder / "refs.json").write_text(json.dumps(list(map(str, refs))))
            self.manifest["arms"][arm] = {"prompt_sha256": trial.digest(prompt),
                "refs": [{"path": p.name, "sha256": trial.digest(p)} for p in refs]}
            (folder / "result.png").write_bytes(f"output-{arm}".encode())
        self.stamp = self.freeze()

    def freeze(self):
        file = self.root / "frozen.json"
        file.write_text(json.dumps(self.manifest))
        return trial.digest(file)

    def test_blind(self):
        result = trial.audit(self.root, self.stamp)
        self.assertEqual(set(result), set(trial.ARMS))
        folder = self.root / "blind"
        names = trial.blind(self.root, self.stamp, folder)
        self.assertEqual(set(names), {"X1.png", "X2.png", "X3.png"})
        key = json.loads((self.root / "blind-key.json").read_text())
        self.assertEqual(set(p.name for p in folder.iterdir()), set(names))
        for name, entry in key["mapping"].items():
            self.assertEqual(trial.digest(folder / name), result[entry["arm"]]["sha256"])
        with self.assertRaises(ValueError):
            trial.blind(self.root, self.stamp, folder)

    def test_tampering(self):
        prompt = self.root / "arms/B/prompt.txt"
        prompt.write_bytes(b"new shot")
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)
        self.manifest["arms"]["B"]["prompt_sha256"] = trial.digest(prompt)
        stamp = self.freeze()
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)
        with self.assertRaises(ValueError):
            trial.audit(self.root, stamp)

    def test_reference_order_and_frozen_bytes(self):
        used = self.root / "arms/B/refs.json"
        used.write_text(json.dumps(list(map(str, reversed(self.refs[:2])))))
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)
        used.write_text(json.dumps(list(map(str, self.refs[:2]))))
        self.refs[0].write_bytes(b"modified")
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)

    def test_incomplete_duplicate_and_reference_reuse(self):
        a, b = [self.root / "arms" / k / "result.png" for k in "AB"]
        a.unlink()
        self.assertEqual(set(trial.audit(self.root, self.stamp)), {"B", "C"})
        with self.assertRaises(ValueError):
            trial.blind(self.root, self.stamp, self.root / "blind")
        a.write_bytes(b.read_bytes())
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)
        a.write_bytes(self.refs[0].read_bytes())
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)
        a.write_bytes(b"unique")
        a.with_suffix(".jpg").write_bytes(b"second attempt")
        with self.assertRaises(ValueError):
            trial.audit(self.root, self.stamp)


if __name__ == "__main__":
    unittest.main()
