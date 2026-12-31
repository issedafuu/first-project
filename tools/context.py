"""Small local handoff for a Godot project. Python 3.9+, no external packages."""
from pathlib import Path
import tempfile
from concurrent.futures import ThreadPoolExecutor
import argparse, hashlib, json, os, re, subprocess, sys

root = Path(__file__).resolve().parents[1]
os.chdir(root)
parser = argparse.ArgumentParser()
parser.add_argument("query", nargs="?", default="")
parser.add_argument("--verify", action="store_true")
parser.add_argument("--brief", action="store_true", help="checkpoint, signature and checks only")
parser.add_argument("--affected", metavar="FILE", help="transitive users and headless tests for res:// file")
parser.add_argument("--jobs", type=int, default=3 if sys.platform.startswith("linux") else 1)
args = parser.parse_args()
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
            if not p.is_symlink() and p.suffix in {".gd", ".tscn", ".godot", ".json", ".tres", ".py", ".cfg", ".uid", ".gdshader", ".svg", ".import", ".txt"}:
                yield p


def signature():
    h = hashlib.sha256()
    for p in inputs():
        data = p.read_bytes().replace(b"\r\n", b"\n")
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
    found = {start}
    while True:
        more = {p for p, deps in paths.items() if found.intersection(deps)} - found
        if not more:
            break
        found.update(more)
    tests = sorted(p for p in found if p.startswith("test") and p.endswith(".gd"))
    yield "Зависимые файлы (явные res://): " + (", ".join(sorted(found - set(tests) - {start})) or "—")
    yield "Связанные тесты: " + (", ".join(tests) or "—")


def index():
    for p in sorted(inputs(), key=lambda path: path.name.startswith("test_")):
        if p.suffix != ".gd":
            continue
        src = p.read_text(encoding="utf8")
        funcs = [f"{m[1]}@{i}" for i, line in enumerate(src.splitlines(), 1)
                 if (m := re.match(r"(?:static )?func (\w+)", line))]
        deps = dependencies(src)
        if not q and p.name.startswith("test"):
            continue
        if not q and len(funcs) > 10:
            funcs = [f"{len(funcs)} функций (поиск по имени файла)"]
        row = f"{p.as_posix()} " + " ".join(funcs)
        if deps:
            row += " → " + ", ".join(deps)
        if q in row.casefold():
            if q and q not in p.as_posix().casefold():
                matches = [f for f in funcs if q in f.casefold()]
                if matches:
                    row = f"{p.as_posix()} " + " ".join(matches)
            yield row
    nodes = json.loads(Path("demo.json").read_text(encoding="utf8"))
    if not q:
        yield f"demo.json — {len(nodes)} узлов. Поиск по ID сцены или перехода."
        yield "Тесты: " + ", ".join(sorted(p.stem for p in root.glob("test*.gd")))
        return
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


def verify():
    checks = [
        ("test.gd", [], "PASS both routes and restart"),
        ("test_save.gd", [], "PASS save replay and types"),
        ("test_editor.gd", [], "PASS editor roundtrip"),
        ("test_projects.gd", [], "PASS isolated projects"),
        ("test_standalone.gd", [], "PASS standalone player"),
        ("test_publish.gd", [], "PASS publish standalone"),
        ("test_frames.gd", [], "PASS frame animation"),
        ("test_light.gd", [], "PASS light and transitions"),
        ("test_rules.gd", [], "PASS delayed rules"),
        ("test_navigation.gd", [], "PASS graph navigation"),
        ("test_visual.gd", [], "PASS visual stage"),
        ("test_composer.gd", [], "PASS shot composer"),
        ("test_camera.gd", [], "PASS camera and replay"),
        ("test_audio.gd", [], "PASS audio transitions"),
        ("test_timeline.gd", [], "PASS timeline parity"),
        ("test_reader.gd", [], "PASS reader slots history preferences"),
        ("test_audit.gd", [], "PASS graph audit"),
        ("tools/audit.gd", [], '"issues":0'),
        ("tools/trace.gd", ["go_pocket","go_train","go_left"], "left"),
        ("tools/trace.gd", ["go_bench","go_train","go_right"], "right")
    ]
    listed = {script for script, _, _ in checks}
    omitted = {p.name for p in root.glob("test*.gd")} - listed
    if omitted:
        sys.exit("Register tests in tools/context.py: " + ", ".join(sorted(omitted)))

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


sig = signature()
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
lines = list(affected(args.affected) if args.affected and not args.verify else index())
limit = 12 if q else 27
report = [Path("WORK_CHECKPOINT.md").read_text(encoding="utf8").strip(),
          f"{mark} · {sig}", "Карта (функция@строка)" if q else
          "Поиск: python tools/context.py <имя> | --affected <файл> | --brief", *(lines[:limit] or ["Нет совпадений"])]
if len(lines) > limit:
    report.append(f"Ещё {len(lines)-limit}. Уточни запрос.")
body = "\n".join(report) + "\n"
if args.verify:
    cache.write_text(body, encoding="utf8")
print("HEAD", git("rev-parse","--short","HEAD") or "—", git("status","--short")[:300])
print("\n".join(report[:2]) if args.brief else body, end="\n" if args.brief else "")
