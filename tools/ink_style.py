"""Offline recovery of the approved drawing references, using only stdlib."""
import hashlib
import json
from pathlib import Path

FOLDER = Path("art/ink_v1")
DIGEST = "c695378cd9d54400782333345368057c8eded04ee9d7013b32870d77645bff51"


def verified(folder=FOLDER):
    data = (folder / "style.json").read_bytes()
    if hashlib.sha256(data).hexdigest() != DIGEST:
        raise ValueError("Повреждены правила ink-characters-v1")
    style = json.loads(data)
    for ref in style["references"]:
        path = folder / ref["file"]
        if path.is_symlink() or hashlib.sha256(path.read_bytes()).hexdigest() != ref["sha256"]:
            raise ValueError(f"Подменён образец {path}")
    return style


def instructions(style, plan, light):
    yield f'{style["title"]} · {style["id"]} · SHA-256 OK'
    yield "Открой и передай в генерацию все три PNG в этом порядке вместе с паспортами из задания."
    for ref in style["references"]:
        yield f'{FOLDER.as_posix()}/{ref["file"]} — {ref["use"]}'
    yield from style["rules"]
    yield style["plans"][plan]
    yield style["light"][light]
    yield "После генерации"
    yield from style["review"]
    yield "Замер по трём рамкам — godot --headless -s tools/check_ink_style.gd -- кадр.png x,y,w,h x,y,w,h x,y,w,h (волосы, щека, кончик носа и рот). См. docs/CHARACTER_STYLE.md."
