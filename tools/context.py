"""Small local handoff for a Godot project. Python 3.9+, no external packages."""
from pathlib import Path
import tempfile
from concurrent.futures import ThreadPoolExecutor
import argparse, hashlib, json, os, re, subprocess, sys

root = Path(__file__).resolve().parents[1]
os.chdir(root)
# Every engine file and headless suite belongs to at least one focused entry.
# Labels keep the offline handoff useful even when there is no shell.
TOPICS = {
    "drape": ("Физика ткани и объём", "tools/self_scan.gd tools/cloth_study.gd tools/light_study.gd editor/light_map.gd editor/guide_marks.gd editor/drape.gd editor/relief.gd editor/ink_probe.gd editor/blocking.gd editor/blocking_render.gd editor/volume.gd editor/blocking_dialog.gd editor/brief.gd editor/characters.gd", "test_garments test_layers test_desk tools/cloth_study test_relief test_drape test_lighting test_volume test_ink test_blocking"),
    "ink": ("Тушь и планы", "tools/velm.py tools/test_velm.py assets/story_projects/velm/look.py assets/story_projects/velm/story.py assets/story_projects/velm/style/v1/boards.gd tools/ink_style.py tools/check_ink_style.gd editor/ink_style.gd editor/ink_planes.gd editor/ink_probe.gd editor/volume.gd editor/ink.gd editor/ink_proof.gd editor/ink_dialog.gd editor/identity.gd editor/brief.gd editor/characters.gd", "test_relief test_drape test_lighting test_volume test_ink test_identity test_identity_generation test_identity_review test_publish"),
    "pocherk": ("Почерк · пропорции и поиск деталей", "editor/pocherk.gd editor/pocherk_session.gd editor/pocherk_portable.gd editor/pocherk_book.gd editor/pocherk_dialog.gd editor/pocherk_review.gd editor/face_canvas.gd editor/identity.gd editor/brief.gd editor/characters.gd tools/pocherk.gd tools/pocherk_lab.gd tools/pocherk_benchmark.gd tools/pack_pocherk.py tools/pocherk_trial.py tools/test_pocherk_trial.py", "test_pocherk test_pocherk_lab test_pocherk_frames test_pocherk_workflow test_pocherk_angles test_pocherk_owner test_pocherk_visibility test_pocherk_portable test_wardrobe test_face test_identity test_identity_history test_identity_generation test_identity_review test_blocking test_publish"),
    "wardrobe": ("Гардероб и проверка вещей", "editor/wardrobe.gd editor/wardrobe_dialog.gd editor/wardrobe_scale.gd editor/accessory_patch.gd editor/face_canvas.gd editor/identity.gd editor/brief.gd editor/characters.gd", "test_wardrobe test_face test_identity test_identity_generation test_identity_history test_identity_review test_identity_review_drafts test_blocking test_publish"),
    "skin": ("Кожа и ракурсы", "editor/spot_alignment.gd editor/skin.gd editor/skin_dialog.gd editor/face_dialog.gd editor/face_canvas.gd editor/multiview.gd editor/multiview_calibration.gd editor/multiview_dialog.gd editor/landmark_alignment.gd editor/landmark_review_dialog.gd editor/mark_patch.gd editor/mark_patch_dialog.gd editor/identity.gd editor/brief.gd editor/characters.gd", "test_spot_alignment test_skin test_face test_identity_generation test_multiview test_multiview_calibration test_multiview_holdout test_multiview_holdout_ui test_landmark_alignment test_identity_landmark_input test_landmark_review_dialog test_landmark_review_entry test_mark_patch test_identity_mark_patch_integrity test_mark_patch_workflow test_mark_patch_dialog test_multiview_calibration_ui test_identity_calibration test_identity_multiview_calibration_prompt test_identity_calibration_exchange test_multiview_dialog test_identity_multiview test_identity_multiview_generation test_identity_multiview_exchange test_identity_source_context test_identity_derivative_integrity test_identity_manual_review test_identity_projection_prompt test_identity_face_integrity test_identity_history test_identity_review test_identity_review_drafts test_blocking test_publish"),
    "face": ("Портреты и сверка лиц", "editor/face.gd editor/face_canvas.gd editor/face_dialog.gd editor/multiview.gd editor/multiview_calibration.gd editor/multiview_dialog.gd editor/landmark_alignment.gd editor/landmark_review_dialog.gd editor/mark_patch.gd editor/mark_patch_dialog.gd editor/identity.gd editor/brief.gd editor/characters.gd", "test_face test_identity test_identity_generation test_multiview test_multiview_calibration test_multiview_holdout test_multiview_holdout_ui test_landmark_alignment test_identity_landmark_input test_landmark_review_dialog test_landmark_review_entry test_mark_patch test_identity_mark_patch_integrity test_mark_patch_workflow test_mark_patch_dialog test_multiview_calibration_ui test_identity_calibration test_identity_multiview_calibration_prompt test_identity_calibration_exchange test_multiview_dialog test_identity_multiview test_identity_multiview_generation test_identity_multiview_exchange test_identity_source_context test_identity_derivative_integrity test_identity_manual_review test_identity_projection_prompt test_identity_face_integrity test_identity_review test_identity_review_drafts test_identity_history test_blocking test_projects test_publish"),
    "transfer": ("Перенос постановки", "editor/transfer.gd editor/editor.gd editor/document.gd editor/writer.gd editor/blocking_dialog.gd visual/picture.gd", "test_transfer test_writer test_frames test_camera test_keyframes test_blocking test_publish"),
    "blocking": ("3D-площадка", "editor/volume.gd editor/blocking.gd editor/blocking_render.gd editor/blocking_dialog.gd editor/characters.gd editor/identity.gd editor/brief.gd", "test_relief test_drape test_lighting test_volume test_blocking test_identity test_projects test_publish"),
    "identity": ("Паспорта и генерация", "editor/multiview.gd editor/multiview_calibration.gd editor/multiview_dialog.gd editor/landmark_alignment.gd editor/landmark_review_dialog.gd editor/mark_patch.gd editor/mark_patch_dialog.gd editor/identity.gd editor/brief.gd editor/characters.gd editor/projects.gd editor/editor.gd", "test_identity test_identity_generation test_multiview test_multiview_calibration test_multiview_holdout test_multiview_holdout_ui test_landmark_alignment test_identity_landmark_input test_landmark_review_dialog test_landmark_review_entry test_mark_patch test_identity_mark_patch_integrity test_mark_patch_workflow test_mark_patch_dialog test_multiview_calibration_ui test_identity_calibration test_identity_multiview_calibration_prompt test_identity_calibration_exchange test_multiview_dialog test_identity_multiview test_identity_multiview_generation test_identity_multiview_exchange test_identity_source_context test_identity_derivative_integrity test_identity_manual_review test_identity_projection_prompt test_identity_face_integrity test_identity_review test_identity_review_drafts test_identity_history test_projects test_publish"),
    "story": ("Ветвление и повторы", "story.gd validate.gd editor/rule.gd tools/trace.gd", "test test_rules test_save test_audit"),
    "graph": ("Карточки и поиск", "editor/editor.gd editor/document.gd editor/navigator.gd editor/writer.gd", "test_editor test_navigation test_rules test_writer"),
    "audit": ("Маршруты", "editor/audit.gd editor/report.gd tools/audit.gd", "test_audit test_rules"),
    "project": ("Проекты и перенос", "editor/catalog.gd editor/projects.gd editor/media.gd editor/library.gd editor/recovery.gd storage.gd", "test_projects test_publish test_editor test_media test_recovery"),
    "reader": ("Чтение и профиль", "main.gd reader/stage.gd reader/profile.gd reader/menu.gd", "test_reader test_save test"),
    "shot": ("Постановка", "visual/art.gd visual/picture.gd visual/dialogue.gd editor/composer.gd", "test_visual test_composer test_camera"),
    "motion": ("Анимация и свет", "visual/camera.gd editor/camera_keys.gd visual/frames.gd visual/light.gd visual/effects.gd editor/animation.gd editor/look.gd", "test_frames test_light test_camera test_keyframes"),
    "timeline": ("Шкала и звук", "editor/timeline.gd editor/ruler.gd editor/curve_plot.gd editor/automation.gd sound/mixer.gd sound/library.gd", "test_audio test_timeline test_frames test_curve"),
    "release": ("Выпуск", "editor/publisher.gd reader/standalone.gd reader/diagnostic.gd tools/windows.py tools/bake.gd", "test_standalone test_publish test_identity_multiview_exchange test_identity_calibration_exchange"),
    "perf": ("Профиль", "tools/measure.py tools/bench.gd tools/test_bench.py tools/texture_bench.gd tools/test_texture_bench.py tools/test_art_plan.py tools/context.py", "test_camera test_frames test_textures"),
}

parser = argparse.ArgumentParser()
parser.add_argument("query", nargs="?", default="")
parser.add_argument("--verify", action="store_true")
parser.add_argument("--brief", action="store_true", help="checkpoint, signature and checks only")
parser.add_argument("--art", nargs="?", const="current", metavar="ID",
                    help="show current art task, one card (A01) or list, without running tests")
parser.add_argument("--affected", metavar="FILE", help="transitive users and headless tests for res:// file")
parser.add_argument("--jobs", type=int, default=3 if sys.platform.startswith("linux") else 1)
parser.add_argument("--focus", choices=TOPICS, help="run focused tests without recording a global PASS")
parser.add_argument("--style", nargs="?", const="medium", choices=["medium","wide","close","detail"],
                    help="verify character references and show generation instructions")
parser.add_argument("--light", choices=["scene","city","dark"])
parser.add_argument("--velm", metavar="CARD", help="recover approved Velm references and a single scene")
parser.add_argument("--cast", nargs="+", help="visible roles for --velm")
parser.add_argument("--board", help="new PNG blocking guide for --velm")
parser.add_argument("--pack", help="write the brief and ordered originals to a new folder for --velm")
args = parser.parse_args()
if args.velm is not None:
    if args.art is not None or args.query or args.verify or args.focus or args.affected or args.brief:
        parser.error("--velm is a standalone lookup")
    import velm
    try:
        velm.deliver(*velm.brief(args.velm, args.cast, args.style, args.light, args.board), pack=args.pack)
    except (OSError, ValueError) as exc:
        sys.exit(f"Вельм · {exc}")
    sys.exit(0)
if args.cast or args.pack or args.board:
    parser.error("--cast, --pack and --board require --velm")
if args.style:
    if args.art is not None or args.query or args.verify or args.focus or args.affected or args.brief:
        parser.error("--style is a standalone lookup")
    import ink_style
    try:
        print("\n".join(ink_style.instructions(ink_style.verified(), args.style, args.light or "scene")))
    except (OSError, ValueError) as exc:
        sys.exit(f"Проверьте оригиналы в art/ink_v1. {exc}")
    sys.exit(0)
if args.light:
    parser.error("--light requires --style")
if args.art is not None and (args.query or args.verify or args.focus or args.affected or args.brief):
    parser.error("--art is a standalone lookup")
if args.focus and args.verify:
    parser.error("choose either --focus or --verify")
if args.jobs < 1:
    parser.error("--jobs must be positive")
q = args.query.casefold()
cache = Path("CONTEXT.md")


def git(*cmd):
    try:
        return subprocess.check_output(["git", *cmd], stderr=subprocess.DEVNULL,
                                       encoding="utf8").strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def inputs():
    for path, folders, names in os.walk("."):
        folders[:] = sorted(f for f in folders if f not in
                            {".godot", ".git", "build", "__pycache__", "assets"})
        for name in sorted(names):
            p = Path(path) / name
            if p.parent == Path("art/ink_v1") and p.suffix == ".png" and not p.is_symlink():
                yield p
            elif not p.is_symlink() and p.suffix in {".gd", ".tscn", ".godot", ".json", ".tres", ".py", ".cfg", ".uid", ".gdshader", ".svg", ".import", ".txt"}:
                yield p


    # Track the inputs read by the dedicated project brief and its checks.
    folder = Path("assets/story_projects/velm")
    for rel in ("look.py","story.py","style/v1/boards.gd","style/v1/manifest.json","studio/story.json","demo/frames.json"):
        if (folder / rel).is_file():
            yield folder / rel
    for pattern in ("demo/art/*.png","studio/art/*.png","style/v1/*.png","scenes/*.txt"):
        yield from sorted(folder.glob(pattern))


def signature():
    h = hashlib.sha256()
    for p in inputs():
        data = p.read_bytes()
        if p.suffix != ".png":
            data = data.replace(b"\r\n", b"\n")
        h.update(p.as_posix().encode() + b"\0" + hashlib.sha256(data).digest())
    return h.hexdigest()[:16]


def dependencies(src):
    return sorted(set(re.findall(r'res://([^"\n]+)"', src)))


def affected(name):
    paths = {p.as_posix(): dependencies(p.read_text(encoding="utf8"))
             for p in inputs() if p.suffix in {".gd", ".tscn", ".tres", ".godot"}}
    start = Path(name.removeprefix("res://")).as_posix()
    if not Path(start).is_file():
        parser.error(f"unknown file {start}")
    yield "Модули: " + (", ".join(key for key, (_, files, _) in TOPICS.items() if start in files.split()) or "—")
    yield "Напрямую: " + (", ".join(sorted(p for p, deps in paths.items() if start in deps)) or "—")
    found = {start}
    while True:
        more = {p for p, deps in paths.items() if found.intersection(deps)} - found
        if not more:
            break
        found.update(more)
    tests = sorted(p for p in found if p.startswith("test") and p.endswith(".gd"))
    yield "Зависимые файлы (явные res://): " + (", ".join(sorted(found - set(tests) - {start})) or "—")
    yield "Связанные тесты: " + (", ".join(tests) or "—")


def topic_line(key):
    title, files, tests = TOPICS[key]
    return f"{key} · {title} — {files} → {tests}"


def coverage():
    catalog = {name for _, files, tests in TOPICS.values()
               for name in files.split() + [t+".gd" for t in tests.split()]}
    present = {p.as_posix() for p in inputs() if p.suffix in {".gd", ".py"}}
    return sorted(present - catalog), sorted(catalog - present)


def index():
    if not q:
        yield from (topic_line(key) for key in TOPICS)
        yield "План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md"
        yield f"{len(list(root.glob('test*.gd')))} тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json."
        extra, missing = coverage()
        if extra or missing:
            yield f"Обнови TOPICS в tools/context.py: добавить {extra}, проверить {missing}"
        return
    if q in TOPICS:
        yield topic_line(q)
    matches = []
    for p in inputs():
        if p.suffix not in {".gd", ".py"}:
            continue
        src = p.read_text(encoding="utf8")
        funcs = [f"{m[1]}@{i}" for i, line in enumerate(src.splitlines(), 1)
                 if (m := re.match(r"(?:static )?(?:func|def) (\w+)", line))]
        deps = dependencies(src) if p.suffix == ".gd" else []
        name = p.as_posix().casefold()
        hits = [f for f in funcs if q in f.casefold()]
        if q in name:
            rank = 0 if q in {name, p.name.casefold()} else 1
        elif hits:
            rank, funcs, deps = 2, hits, []
        elif any(q in d.casefold() for d in deps):
            rank, funcs, deps = 3, [], [d for d in deps if q in d.casefold()]
        else:
            continue
        row = " ".join([p.as_posix(), *funcs])
        if deps:
            row += " → " + ", ".join(deps)
        matches.append((rank, row))
    yield from (row for _, row in sorted(matches))
    nodes = json.loads(Path("demo.json").read_text(encoding="utf8"))
    for name, node in nodes.items():
        edges = [e["id"] + "→" + e["to"] for e in node.get("choices", [])]
        row = "demo.json " + name + " " + (", ".join(edges) or "END")
        audio = node.get("audio", {})
        tracks = [key + "=" + audio[key]["clip"] for key in ("music","bed","air") if key in audio]
        tracks += [f"{c['clip']}@{c['at']}s" for c in audio.get("cues", [])]
        if tracks:
            row += " / " + ", ".join(tracks)
        if q in row.casefold():
            yield row


def art_task(checkpoint, request):
    # The Markdown is the only task catalogue. A missing cursor must never
    # restart the first task or silently fall back to a different project.
    plan = Path("docs/ART_PLAN.md").read_text(encoding="utf8")
    sections = re.split(r"^## ", plan, flags=re.MULTILINE)
    common = sections[1].strip() if len(sections) > 1 else ""
    if not common.startswith("Общие правила") or len(sections) < 3:
        parser.error("check docs/ART_PLAN.md headings")
    cards = {}
    for section in sections[2:]:
        key, sep, title = section.partition("\n")[0].partition(" · ")
        if not re.fullmatch(r"A[0-9]{2}", key) or not sep or not title or key in cards:
            parser.error("bad or duplicate art heading: " + key)
        cards[key] = section.strip()
    if request.lower() == "list":
        return "\n".join(card.splitlines()[0] for card in cards.values())
    key = request.upper()
    prefix = ""
    if request.lower() == "current":
        cursor = re.findall(r"^Текущая карточка — (\S+)[ \t]*$", checkpoint, re.MULTILINE)
        if len(cursor) != 1:
            parser.error("check WORK_CHECKPOINT.md cursor or choose --art ID from --art list")
        key = cursor[0]
        if key == "DONE":
            return checkpoint
        prefix = checkpoint + "\n\n"
    if key not in cards:
        parser.error("unknown art card, see --art list")
    return prefix + cards[key] + "\n\n" + common


def verify():
    if args.focus in (None, "ink", "release"):
        import ink_style
        ink_style.verified()
        print("Verified ink-characters-v1 and three PNG originals")
        import velm
        velm.verify_project()
        subprocess.run([sys.executable, "tools/test_velm.py"], check=True)
    checks = [
        ("test_relief.gd", [], "PASS relief"),
        ("test_drape.gd", [], "PASS drape"),
        ("test_garments.gd", [], "PASS garments"),
        ("test_layers.gd", [], "PASS layers"),
        ("test_desk.gd", [], "PASS desk"),
        ("test_volume.gd", [], "PASS volume"),
        ("test_lighting.gd", [], "PASS lighting"),
        ("tools/cloth_study.gd", [], "PASS cloth study"),
        ("test_ink.gd", [], "PASS ink series"),
        ("test.gd", [], "PASS both routes and restart"),
        ("test_blocking.gd", [], "PASS blocking workflow"),
        ("test_spot_alignment.gd", [], "PASS spot alignment"),
        ("test_pocherk.gd", [], "PASS pocherk core"),
        ("test_pocherk_lab.gd", [], "PASS pocherk lab"),
        ("test_pocherk_frames.gd", [], "PASS pocherk frames"),
        ("test_pocherk_workflow.gd", [], "PASS pocherk workflow"),
        ("test_pocherk_angles.gd", [], "PASS pocherk angles"),
        ("test_pocherk_owner.gd", [], "PASS pocherk owner"),
        ("test_pocherk_visibility.gd", [], "PASS pocherk visibility"),
        ("test_pocherk_portable.gd", [], "PASS pocherk portable"),
        ("test_wardrobe.gd", [], "PASS wardrobe"),
        ("test_skin.gd", [], "PASS skin projection"),
        ("test_face.gd", [], "PASS portrait continuity"),
        ("test_multiview.gd", [], "PASS multiview references"),
        ("test_multiview_calibration.gd", [], "PASS multiview calibration"),
        ("test_multiview_holdout.gd", [], "PASS multiview holdout"),
        ("test_multiview_holdout_ui.gd", [], "PASS multiview holdout UI source overlay and integrity"),
        ("test_landmark_alignment.gd", [], "PASS landmark alignment"),
        ("test_identity_landmark_input.gd", [], "PASS identity landmark review input integrity"),
        ("test_landmark_review_dialog.gd", [], "PASS landmark review dialog read-only diagnostic"),
        ("test_landmark_review_entry.gd", [], "PASS landmark review entry exact selected role and read-only review"),
        ("test_mark_patch.gd", [], "PASS mark patch bounded local clone"),
        ("test_identity_mark_patch_integrity.gd", [], "PASS identity mark patch integrity"),
        ("test_mark_patch_workflow.gd", [], "PASS mark patch workflow and author exchange"),
        ("test_mark_patch_dialog.gd", [], "PASS mark patch dialog explicit safety and pending copy"),
        ("test_multiview_calibration_ui.gd", [], "PASS multiview calibration UI baseline and draft protection"),
        ("test_identity_calibration.gd", [], "PASS identity calibration"),
        ("test_identity_multiview_calibration_prompt.gd", [], "PASS identity multiview calibration prompt"),
        ("test_identity_calibration_exchange.gd", [], "PASS calibration author exchange"),
        ("test_multiview_dialog.gd", [], "PASS multiview author UI draft revision and angle controls"),
        ("test_identity_multiview.gd", [], "PASS identity multiview"),
        ("test_identity_multiview_generation.gd", [], "PASS identity multiview generation"),
        ("test_identity_multiview_exchange.gd", [], "PASS multiview author exchange"),
        ("test_identity_projection_prompt.gd", [], "PASS identity projection prompt"),
        ("test_identity_face_integrity.gd", [], "PASS identity face integrity"),
        ("test_identity_source_context.gd", [], "PASS identity source context"),
        ("test_identity_derivative_integrity.gd", [], "PASS identity derivative integrity"),
        ("test_identity_manual_review.gd", [], "PASS identity manual review restoration and integrity"),
        ("test_identity_review_drafts.gd", [], "PASS identity review correction drafts and hidden decisions"),
        ("test_identity.gd", [], "PASS identity workflow"),
        ("test_identity_generation.gd", [], "PASS identity generation reference ranking"),
        ("test_identity_review.gd", [], "PASS identity review gates, revisions and candidate isolation"),
        ("test_identity_history.gd", [], "PASS identity history"),
        ("test_save.gd", [], "PASS save replay and types"),
        ("test_editor.gd", [], "PASS editor roundtrip"),
        ("test_projects.gd", [], "PASS isolated projects"),
        ("test_media.gd", [], "PASS media relinking"),
        ("test_recovery.gd", [], "PASS editor recovery"),
        ("test_standalone.gd", [], "PASS standalone player"),
        ("test_publish.gd", [], "PASS publish standalone"),
        ("test_frames.gd", [], "PASS frame animation"),
        ("test_textures.gd", [], "PASS texture budget"),
        ("test_light.gd", [], "PASS light and transitions"),
        ("test_rules.gd", [], "PASS delayed rules"),
        ("test_navigation.gd", [], "PASS graph navigation"),
        ("test_transfer.gd", [], "PASS presentation transfer"),
        ("test_writer.gd", [], "PASS writer sequence"),
        ("test_visual.gd", [], "PASS visual stage"),
        ("test_composer.gd", [], "PASS shot composer"),
        ("test_camera.gd", [], "PASS camera and replay"),
        ("test_keyframes.gd", [], "PASS camera keys"),
        ("test_audio.gd", [], "PASS audio transitions"),
        ("test_curve.gd", [], "PASS volume automation"),
        ("test_timeline.gd", [], "PASS timeline parity"),
        ("test_reader.gd", [], "PASS reader slots history preferences"),
        ("test_audit.gd", [], "PASS graph audit"),
        ("tools/audit.gd", [], '"issues":0'),
        ("tools/trace.gd", ["go_pocket","go_train","go_left"], "left"),
        ("tools/trace.gd", ["go_bench","go_train","go_right"], "right")
    ]
    extra, missing = coverage()
    if extra or missing:
        sys.exit(f"Update TOPICS: unlisted {extra}, missing {missing}")
    listed = {script for script, _, _ in checks}
    omitted = {p.name for p in root.glob("test*.gd")} - listed
    if omitted:
        sys.exit("Register tests in tools/context.py: " + ", ".join(sorted(omitted)))

    if args.focus:
        targets = {t+".gd" for t in TOPICS[args.focus][2].split()}
        checks = [check for check in checks if check[0] in targets]
        print(topic_line(args.focus))

    def exercise(check):
        script, route, expected = check
        with tempfile.TemporaryDirectory() as profile:
            env = os.environ.copy()
            if sys.platform.startswith("linux"):
                env.update(XDG_DATA_HOME=profile, XDG_CONFIG_HOME=profile, XDG_CACHE_HOME=profile)
            try:
                result = subprocess.run(["godot", "--headless", "-s", script, "--", *route],
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                        encoding="utf8", timeout=45, env=env)
            except subprocess.TimeoutExpired as e:
                sys.exit(f"{script} timeout " + (e.stdout or b"")[-1200:].decode(errors="replace"))
        log = result.stdout.strip()
        if result.returncode or "ERROR:" in log or "leaked at exit" in log or expected not in log:
            sys.exit(script + " failed\n" + log[-1600:])
        if route:
            state = json.loads(log.splitlines()[-1])
            if state["node"] != expected or state["status"] != "end":
                sys.exit("Unexpected route end")

    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        list(pool.map(exercise, checks))
    print(f"Verified {len(checks)} checks")
    if not args.focus or args.focus == "perf":
        subprocess.run([sys.executable, "tools/test_art_plan.py"], check=True)
    if not args.focus or args.focus == "pocherk":
        subprocess.run([sys.executable, "tools/test_pocherk_trial.py"], check=True)
        print("Verified Pocherk trial audit")


sig = signature()
if args.focus:
    verify()
    sys.exit(0)
if args.verify:
    verify()
    if sig != signature():
        sys.exit("Inputs changed during tests")
    q = ""
mark = "PASS Linux headless" if sys.platform.startswith("linux") else "PASS headless"
old = cache.read_text(encoding="utf8") if cache.exists() else ""
if not args.verify:
    mark = next((line.split(" · ")[0] for line in old.splitlines()
                 if line.startswith("PASS ") and line.endswith(" · " + sig)), "RETEST")
checkpoint = Path("WORK_CHECKPOINT.md").read_text(encoding="utf8").strip()
if args.art is not None:
    task = art_task(checkpoint, args.art)
    print("HEAD", git("rev-parse", "--short", "HEAD") or "—", "·", mark, "·", sig)
    print(task)
    sys.exit(0)
lines = list(affected(args.affected) if args.affected and not args.verify else index())
limit = 12 if q else 27
report = [checkpoint,
          f"{mark} · {sig}", "Карта (функция@строка)" if q else
          "python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief", *(lines[:limit] or ["Нет совпадений"])]
if len(lines) > limit:
    report.append(f"Ещё {len(lines)-limit}. Уточни запрос.")
body = "\n".join(report) + "\n"
if args.verify:
    cache.write_text(body, encoding="utf8")
print("HEAD", git("rev-parse","--short","HEAD") or "—", git("status","--short")[:300])
print("\n".join(report[:2]) if args.brief else body, end="\n" if args.brief else "")
