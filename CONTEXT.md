# T12 · быстрый ввод диалога
«+ Реплики после сцены» создаёт до 64 карточек с предпросмотром и тремя вариантами переноса постановки. test_writer.gd проверяет разбор, сохранение веток, автоматические переходы и единую отмену.
Далее повторное использование постановки между существующими сценами и непрерывность анимации, затем T13. Windows GUI и E13 открыты.

## Review · достоверность замера
В tools/bench.gd два демонстрационных маршрута проверяются по ID, назначению и финалу; статистика начинается после обоих прогревов. Для восьми слоёв сверяются фактические кадры через 1 и 2 с вне замера. Регрессии: python tools/test_bench.py. Интервал до следующего тика Godot не является временем вывода кадра.
PASS Linux headless · c7463dc0e4b25d97
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
story · Ветвление и повторы — story.gd validate.gd editor/rule.gd tools/trace.gd → test test_rules test_save test_audit
graph · Карточки и поиск — editor/editor.gd editor/document.gd editor/navigator.gd editor/writer.gd → test_editor test_navigation test_rules test_writer
audit · Маршруты — editor/audit.gd editor/report.gd tools/audit.gd → test_audit test_rules
project · Проекты и перенос — editor/catalog.gd editor/projects.gd editor/media.gd editor/library.gd editor/recovery.gd storage.gd → test_projects test_publish test_editor test_media test_recovery
reader · Чтение и профиль — main.gd reader/stage.gd reader/profile.gd reader/menu.gd → test_reader test_save test
shot · Постановка — visual/art.gd visual/picture.gd visual/dialogue.gd editor/composer.gd → test_visual test_composer test_camera
motion · Анимация и свет — visual/camera.gd editor/camera_keys.gd visual/frames.gd visual/light.gd visual/effects.gd editor/animation.gd editor/look.gd → test_frames test_light test_camera test_keyframes
timeline · Шкала и звук — editor/timeline.gd editor/ruler.gd editor/curve_plot.gd editor/automation.gd sound/mixer.gd sound/library.gd → test_audio test_timeline test_frames test_curve
release · Выпуск — editor/publisher.gd reader/standalone.gd reader/diagnostic.gd tools/windows.py tools/bake.gd → test_standalone test_publish
perf · Профиль — tools/measure.py tools/bench.gd tools/test_bench.py tools/texture_bench.gd tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
23 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
