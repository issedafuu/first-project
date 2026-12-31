# T6 · сквозная проверка Studio
tools/windows.py --with-player с Windows или --linux-template запускает экспорт временного проекта из собранного редактора и проверяет состав и запуск созданной новеллы. Linux headless прошёл тест Studio от выпуска до запуска, 78 и 45 записей PCK.
Далее T7 — библиотека и диагностика по сценам. Windows GUI и E13 открыты.
PASS Linux headless · d68f42a1b68162a4
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
story · Ветвление и повторы — story.gd validate.gd editor/rule.gd tools/trace.gd → test test_rules test_save test_audit
graph · Карточки и поиск — editor/editor.gd editor/document.gd editor/navigator.gd → test_editor test_navigation test_rules
audit · Маршруты — editor/audit.gd editor/report.gd tools/audit.gd → test_audit test_rules
project · Проекты и перенос — editor/catalog.gd editor/projects.gd storage.gd → test_projects test_publish test_editor
reader · Чтение и профиль — main.gd reader/stage.gd reader/profile.gd reader/menu.gd → test_reader test_save test
shot · Постановка — visual/art.gd visual/picture.gd visual/dialogue.gd editor/composer.gd → test_visual test_composer test_camera
motion · Анимация и свет — visual/frames.gd visual/light.gd visual/effects.gd editor/animation.gd editor/look.gd → test_frames test_light test_camera
timeline · Шкала и звук — editor/timeline.gd editor/ruler.gd sound/mixer.gd sound/library.gd → test_audio test_timeline test_frames
release · Выпуск — editor/publisher.gd reader/standalone.gd reader/diagnostic.gd tools/windows.py tools/bake.gd → test_standalone test_publish
perf · Профиль — tools/measure.py tools/bench.gd tools/context.py → test_camera test_frames
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
17 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
