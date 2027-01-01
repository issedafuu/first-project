"""Audit a private A/B/C prompt trial and label first-attempt images for blind review.

This checks bytes and experimental layout, not whether an image resembles anyone.
Keep the trial folder outside the public repository. No network or generation.
"""
from pathlib import Path
import argparse
import hashlib
import json
import random
import shutil

ARMS = ("A", "B", "C")
IMAGE_TYPES = {".png", ".jpg", ".jpeg", ".webp"}


def digest(path):
    with path.open("rb") as handle:
        h = hashlib.sha256()
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def file_inside(root, relative):
    if not isinstance(relative, str):
        raise ValueError("File path must be a string")
    rel = Path(relative)
    if rel.is_absolute() or ".." in rel.parts:
        raise ValueError("File path must remain inside private trial")
    p = root / rel
    if not p.is_file() or p.resolve() != p:
        raise ValueError(f"Missing file or indirect path: {relative}")
    return p


def audit(root, frozen_sha):
    root = root.resolve()
    frozen = file_inside(root, "frozen.json")
    if digest(frozen) != frozen_sha:
        raise ValueError("Frozen manifest changed")
    manifest = json.loads(frozen.read_text(encoding="utf8"))
    arms = manifest["arms"]
    if set(arms) != set(ARMS):
        raise ValueError("Expected exactly A, B, C")
    base = file_inside(root, "base.txt").read_bytes()
    if not base.strip():
        raise ValueError("Empty base prompt")
    refs_by_arm = {}
    result = {}
    for arm in ARMS:
        folder = f"arms/{arm}"
        prompt = file_inside(root, f"{folder}/prompt.txt")
        raw = prompt.read_bytes()
        entry = arms[arm]
        if digest(prompt) != entry["prompt_sha256"]:
            raise ValueError(f"{arm}: prompt altered after freeze")
        if (arm == "A" and raw != base) or (arm != "A" and
                (not raw.startswith(base) or not raw[len(base):].strip())):
            raise ValueError(f"{arm}: common base prompt not preserved")
        refs = []
        for ref in entry["refs"]:
            p = file_inside(root, ref["path"])
            if p.suffix.lower() not in IMAGE_TYPES or digest(p) != ref["sha256"]:
                raise ValueError(f"{arm}: reference changed or invalid type")
            refs.append(p)
        # The ordered actual input list is independent of the frozen record.
        used = json.loads(file_inside(root, f"{folder}/refs.json").read_text(encoding="utf8"))
        if not isinstance(used, list) or [Path(p) for p in used] != refs:
            raise ValueError(f"{arm}: actual attachment order/path differs")
        if not 2 <= len(refs) <= 5 or len({digest(p) for p in refs}) != len(refs):
            raise ValueError(f"{arm}: require two distinct portraits and <=5 distinct files")
        refs_by_arm[arm] = refs
        # First attempt is the only result allowed by this mini-trial format.
        candidates = [p for p in (root / folder).iterdir()
                      if p.name.startswith("result.") and p.suffix.lower() in IMAGE_TYPES]
        if len(candidates) > 1:
            raise ValueError(f"{arm}: multiple result images; keep trials separate")
        if candidates:
            p = file_inside(root, str(candidates[0].relative_to(root)))
            result[arm] = {"image": p, "sha256": digest(p)}
    a, b, c = (refs_by_arm[k] for k in ARMS)
    if len(a) != 2 or b != a or len(c) <= 2 or c[:2] != a:
        raise ValueError("B must use A's portraits; C must append detail crops only")
    if any(v["sha256"] in {digest(p) for paths in refs_by_arm.values() for p in paths}
           for v in result.values()):
        raise ValueError("Result is identical to an input reference")
    if len({v["sha256"] for v in result.values()}) != len(result):
        raise ValueError("Duplicate result bytes across arms")
    return result


def blind(root, frozen_sha, output):
    root = root.resolve()
    result = audit(root, frozen_sha)
    if set(result) != set(ARMS):
        raise ValueError("All three first attempts required for full blind comparison")
    output = output.resolve()
    key = root / "blind-key.json"
    if output.exists() or key.exists():
        raise ValueError("Refuse to replace an existing blind set or key")
    # Mapping is kept outside the reviewer folder. Do not send it to reviewers.
    if output == root or output in key.parents:
        raise ValueError("Blind folder must not enclose the trial or key")
    perm = list(ARMS)
    random.SystemRandom().shuffle(perm)
    output.mkdir(parents=True)
    mapping = {}
    for i, arm in enumerate(perm, 1):
        item = result[arm]
        name = f"X{i}{item['image'].suffix.lower()}"
        shutil.copyfile(item["image"], output / name)
        if digest(output / name) != item["sha256"]:
            raise ValueError("Blind copy hash mismatch")
        mapping[name] = {"arm": arm, "sha256": item["sha256"]}
    with key.open("x", encoding="utf8") as handle:
        json.dump({"manifest_sha256": frozen_sha, "mapping": mapping}, handle, indent=2)
    return list(mapping)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("--frozen-sha", required=True, help="SHA-256 recorded BEFORE generation")
    parser.add_argument("--blind", type=Path, help="new private reviewer folder, all three attempts required")
    args = parser.parse_args()
    try:
        if args.blind:
            print(json.dumps({"blind_files": blind(args.root, args.frozen_sha, args.blind)}))
        else:
            result = audit(args.root, args.frozen_sha)
            print(json.dumps({"inputs_verified": True, "first_attempts": {k: v["sha256"] for k,v in result.items()}}))
    except (ValueError, KeyError, TypeError, OSError) as exc:
        parser.exit(1, f"Trial rejected: {exc}\n")


if __name__ == "__main__":
    main()
