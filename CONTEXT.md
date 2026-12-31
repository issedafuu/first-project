# T9 · восстановление редактора
editor/recovery.gd создаёт локальные копии несохранённых правок с интервалом 5 с. Проверяет базовый файл и предотвращает тихую перезапись. test_recovery.gd — сбои, незавершённые ответы, резерв, конфликт, выход.
Далее сквозная сборка Studio после T7–T9 и расширение технической очереди. Нативная Windows GUI и E13 открыты.
PASS Linux headless · 1d4843f48de88f95
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
story · Ветвление и повторы — story.gd validate.gd editor/rule.gd tools/trace.gd → test test_rules test_save test_audit
graph · Карточки и поиск — editor/editor.gd editor/document.gd editor/navigator.gd → test_editor test_navigation test_rules
audit · Маршруты — editor/audit.gd editor/report.gd tools/audit.gd → test_audit test_rules
project · Проекты и перенос — editor/catalog.gd editor/projects.gd editor/media.gd editor/library.gd editor/recovery.gd storage.gd → test_projects test_publish test_editor test_media test_recovery
reader · Чтение и профиль — main.gd reader/stage.gd reader/profile.gd reader/menu.gd → test_reader test_save test
shot · Постановка — visual/art.gd visual/picture.gd visual/dialogue.gd editor/composer.gd → test_visual test_composer test_camera
motion · Анимация и свет — visual/frames.gd visual/light.gd visual/effects.gd editor/animation.gd editor/look.gd → test_frames test_light test_camera
timeline · Шкала и звук — editor/timeline.gd editor/ruler.gd sound/mixer.gd sound/library.gd → test_audio test_timeline test_frames
release · Выпуск — editor/publisher.gd reader/standalone.gd reader/diagnostic.gd tools/windows.py tools/bake.gd → test_standalone test_publish
perf · Профиль — tools/measure.py tools/bench.gd tools/texture_bench.gd tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
20 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
