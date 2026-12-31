"""Exercise the benchmark entry point in a disposable copy; no timing thresholds."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def run(folder, profile):
    env = dict(os.environ, XDG_DATA_HOME=str(profile), XDG_CONFIG_HOME=str(profile),
               XDG_CACHE_HOME=str(profile), APPDATA=str(profile), LOCALAPPDATA=str(profile))
    return subprocess.run(['godot', '--headless', '--max-fps', '0', '-s', 'tools/bench.gd'],
                          cwd=folder, env=env, encoding='utf8', errors='replace',
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=90)


def main():
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp) / 'project'
        profile = Path(temp) / 'profile'
        # Only the neutral source checkout; do not stage caches, settings, or user:// files.
        tracked = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT).decode().split('\0')
        files = [p for p in tracked if Path(p).suffix in {'.gd', '.tscn', '.gdshader', '.tres'}]
        for name in files + ['project.godot', 'demo.json']:
            dest = folder / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, dest)
        story = folder / 'demo.json'
        demo = json.loads(story.read_text(encoding='utf8'))
        # Reordering buttons must not change the order of profiled endings.
        demo['start']['choices'].reverse()
        story.write_text(json.dumps(demo, ensure_ascii=False), encoding='utf8')
        ok = run(folder, profile)
        records = [line[6:] for line in ok.stdout.splitlines() if line.startswith('BENCH ')]
        assert ok.returncode == 0 and 'ERROR:' not in ok.stdout and len(records) == 1, ok.stdout[-2400:]
        data = json.loads(records[0])
        assert data['route_ends'] == ['left', 'right'] * 6, data
        assert len(data['cold_ms']) == len(data['alternate_ms']) == 4, data
        assert data['cut_samples'] == 40 and data['steady_tick_samples'] == 120, data
        assert data['cut_tick_p95_ms'] >= data['cut_p95_ms'] >= 0, data
        # An unavailable transition used to be a silent no-op/successful BENCH.
        change = next(e for e in demo['start']['choices'] if e['id'] == 'go_pocket')
        change['id'] = 'renamed_pocket'
        story.write_text(json.dumps(demo, ensure_ascii=False), encoding='utf8')
        bad = run(folder, profile)
        assert bad.returncode != 0 and 'go_pocket' in bad.stdout, bad.stdout[-2400:]
        assert not any(line.startswith('BENCH ') for line in bad.stdout.splitlines()), bad.stdout[-2400:]
        change.update(id='go_pocket', to='bench')
        story.write_text(json.dumps(demo, ensure_ascii=False), encoding='utf8')
        wrong = run(folder, profile)
        assert wrong.returncode != 0 and 'expected pocket after go_pocket; got bench' in wrong.stdout, wrong.stdout[-2400:]
        assert not any(line.startswith('BENCH ') for line in wrong.stdout.splitlines()), wrong.stdout[-2400:]
        print('PASS benchmark: both endings, two warmups, 40 cuts/120 steady ticks; missing and misdirected edges rejected')


if __name__ == '__main__':
    main()
