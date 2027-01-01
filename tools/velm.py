"""Короткое задание для следующего кадра. Работает из корня без сети."""
from pathlib import Path
import json
import shutil
import sys

import ink_style

BASE = Path("assets/story_projects/velm")
sys.path.insert(0, str(BASE.resolve()))
import look
import story
sys.path.pop(0)


def brief(key, cast=None, plan=None, light=None, board=None):
    ink = ink_style.verified()
    edition = look.verified(layout=True)
    key = key.lower()
    approved = edition["approved"]
    if key not in story.C:
        raise ValueError("Нужен ID карточки, например jump или till. Список для главы — python assets/story_projects/velm/story.py show 05")
    card = story.C[key]
    scene = story.S[card["scene"]]
    info = approved.get(key, {})
    if not cast:
        cast = info.get("cast", [])
    cast = list(dict.fromkeys(cast))
    unknown = set(cast) - edition["cast"].keys()
    if unknown:
        raise ValueError("Роли для --cast: " + ", ".join(edition["cast"]))
    plan = plan or info.get("plan", "medium")
    light = light or info.get("light", "scene")
    refs = [(ink_style.FOLDER / ref["file"], ref["use"]) for ref in ink["references"]]
    # The original three are permanent. Put the closest accepted shot next.
    order = ["jump","till"] if plan == "wide" or "ida" in cast and "felix" not in cast else ["till","jump"]
    notes = {"jump":"Утверждено. Пропорции Иды, свет, силуэт, жест и расстояние.",
             "till":"Утверждено. Мартин слева, Феликс справа. Лица, волосы, взгляд, контакт с предметами."}
    for ref in order:
        refs.append((BASE / "demo/art" / (ref+".png"), notes[ref]))
    extra = {info["sheet"]} if info else set()
    if set(cast) & {"ida","nora"}:
        extra.add("flat")
    if "boy" in cast:
        extra.add("water")
    for ref in sorted(extra):
        refs.append((BASE / "demo/art" / (ref+".png"), "Ранее нарисованный лист для стыка. Не копировать сетку и позы."))
    if info and not board:
        board = BASE / "style/v1" / (key + ".png")
    if board:
        board = Path(board)
        if board.is_symlink() or not board.is_file() or board.suffix.lower() != ".png":
            raise ValueError("Для --board нужен обычный PNG с постановкой из движка")
        refs.append((board, "Только камера, масштаб и поза из Godot. Не переносить геометрию, лица и цвет манекенов."))
    lines = [edition["id"]+" · "+ink["id"]+" · "+card["scene"]+" / "+key,
             "Приложить изображения по порядку. Первые три задают перо, следующие два — сам Вельм."]
    lines += [f"{i:02} {path.name} — {use}" for i,(path,use) in enumerate(refs,1)]
    lines += [*edition["brief"], *ink["rules"], ink["plans"][plan], ink["light"][light]]
    lines.extend(edition["cast"][role] for role in cast)
    if not cast:
        lines.append("Состав кадра пока не задан. Уточнить присутствующих через --cast. Не рисовать всех говорящих по умолчанию.")
    lines += [scene["title"]+" · "+scene["when"], info.get("direction",scene["note"]), story.plain(card["lines"])]
    lines.append("Перед приёмкой сверить оба лица по отдельности, точку взгляда, кисти и читаемость силуэта в миниатюре. Новая проба не заменяет утверждённые оригиналы.")
    return refs, "\n".join(lines)


def deliver(refs, prompt, pack=None):
    if not pack:
        print("\n".join(f"{i:02} {path}" for i,(path,_) in enumerate(refs,1)))
        print(prompt)
        return
    folder = Path(pack)
    folder.mkdir(parents=True, exist_ok=False)
    for i,(path,_) in enumerate(refs,1):
        shutil.copyfile(path, folder / f"{i:02}-{path.name}")
    (folder/"PROMPT.txt").write_text(prompt+"\n", encoding="utf-8")
    print(f"{folder} · {len(refs)} PNG · PROMPT.txt")


def verify_project():
    info = look.verified(studio=True, layout=True)
    nodes = json.loads((BASE/"studio/story.json").read_text(encoding="utf-8"))
    demo = json.loads((BASE/"demo/frames.json").read_text(encoding="utf-8"))
    for k,item in info["approved"].items():
        if nodes[k].get("shot") != {"back": k+".png","motion":{"camera":item["camera"]}}:
            raise ValueError("Studio · "+k)
        if demo[k][0] != k or demo[k][8:] != [item["camera"]]:
            raise ValueError("Демо · "+k)
    print("Verified velm-ink-v1 · jump + till · Studio + demo")
