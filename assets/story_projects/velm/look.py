"""Вельм. Общие оригиналы и движение камеры для Studio, демо и HTML."""
import hashlib
import json
from pathlib import Path

BASE = Path(__file__).resolve().parent
DIGEST = "68a4148326fe5f369384ae3704e5c44df147a759c830bcc5d8cd1aba7217ab95"


def check(path, expected, text=False):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f"Нет исходного файла {path}")
    data = path.read_bytes()
    if text:
        data = data.replace(b"\r\n", b"\n")
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Изменён эталон {path}. Восстановите оригинал из Git.")
    return data


def verified(base=BASE, *, studio=False, layout=False):
    folder = base / "style/v1"
    edition = json.loads(check(folder / "manifest.json", DIGEST, True))
    for key, info in edition["approved"].items():
        name = key + ".png"
        check(base / "demo/art" / name, info["sha256"])
        if studio:
            check(base / "studio/art" / name, info["sha256"])
        if layout:
            check(folder / name, info["layout"])
    for key, digest in edition["sheets"].items():
        check(base / "demo/art" / (key + ".png"), digest)
    return edition


def install(graph):
    edition = verified()
    art = BASE / "studio/art"
    art.mkdir(exist_ok=True)
    for key, info in edition["approved"].items():
        name = key + ".png"
        target = art / name
        if target.exists() or target.is_symlink():
            check(target, info["sha256"])
        else:
            target.write_bytes((BASE / "demo/art" / name).read_bytes())
        graph[key]["shot"] = {"back": name, "motion": {"camera": info["camera"]}}
