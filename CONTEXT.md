# T16 · 3D-площадка
Именованный проект → Персонажи → Задание → 3D-площадка. Шаблоны, позы, камера по глазам, свет, PNG, версии обликов T15. Постановка хранится в identity по ID карточки. См. docs/T16.md и docs/T15.md. Проверка — python tools/context.py --focus blocking.
Далее проверить окна и скорость на Windows, затем склейку на согласованных портретах. T12 — быстрый ввод готов, перенос постановки и непрерывность анимации остаются перед T13. E13 — текстовая версия в assets/story_projects/ne-po-puti.
PASS Linux headless · 9d672143da025b34
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
blocking · 3D-площадка — editor/blocking.gd editor/blocking_render.gd editor/blocking_dialog.gd editor/characters.gd editor/identity.gd editor/brief.gd → test_blocking test_identity test_projects test_publish
identity · Паспорта и генерация — editor/identity.gd editor/brief.gd editor/characters.gd editor/projects.gd editor/editor.gd → test_identity test_projects test_publish
story · Ветвление и повторы — story.gd validate.gd editor/rule.gd tools/trace.gd → test test_rules test_save test_audit
graph · Карточки и поиск — editor/editor.gd editor/document.gd editor/navigator.gd editor/writer.gd → test_editor test_navigation test_rules test_writer
audit · Маршруты — editor/audit.gd editor/report.gd tools/audit.gd → test_audit test_rules
project · Проекты и перенос — editor/catalog.gd editor/projects.gd editor/media.gd editor/library.gd editor/recovery.gd storage.gd → test_projects test_publish test_editor test_media test_recovery
reader · Чтение и профиль — main.gd reader/stage.gd reader/profile.gd reader/menu.gd → test_reader test_save test
shot · Постановка — visual/art.gd visual/picture.gd visual/dialogue.gd editor/composer.gd → test_visual test_composer test_camera
motion · Анимация и свет — visual/camera.gd editor/camera_keys.gd visual/frames.gd visual/light.gd visual/effects.gd editor/animation.gd editor/look.gd → test_frames test_light test_camera test_keyframes
timeline · Шкала и звук — editor/timeline.gd editor/ruler.gd editor/curve_plot.gd editor/automation.gd sound/mixer.gd sound/library.gd → test_audio test_timeline test_frames test_curve
release · Выпуск — editor/publisher.gd reader/standalone.gd reader/diagnostic.gd tools/windows.py tools/bake.gd → test_standalone test_publish
perf · Профиль — tools/measure.py tools/bench.gd tools/texture_bench.gd tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
25 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
