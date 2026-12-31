# T15+ · постоянство внешности персонажей
Первый цикл усиления: защищены утверждённые эталоны/история ревизий; референсы в заданиях упорядочены по ракурсу и эмоции с приоритетом лица; приёмка требует ручной сверки каждой роли; принятому кадру проверяется происхождение при переносе и выпуске. T16 получил повторяемые параметры лица и контроль склейки по глазам. Новые тесты history/generation/review. См. docs/CHARACTER_IDENTITY.md, docs/IDENTITY_ACCEPTANCE.md, docs/T16.md. Проверка — python tools/context.py --focus identity и --verify.
Далее T15+ — художественная контрольная серия (не обещать 100% сходство, нужны реальные генерации и оценка авторов), закрепление её результатов и устранение подтверждённых слабых мест. Windows Studio и передача проекта второму автору требуют отдельной проверки. T12 выполнен; T13 (диагностика пути и совместимость сохранений) остаётся отдельным этапом. E13 — текстовая версия в assets/story_projects/ne-po-puti.
PASS Linux headless · 6a1a1e9550d664d8
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
transfer · Перенос постановки — editor/transfer.gd editor/editor.gd editor/document.gd editor/writer.gd editor/blocking_dialog.gd visual/picture.gd → test_transfer test_writer test_frames test_camera test_keyframes test_blocking test_publish
blocking · 3D-площадка — editor/blocking.gd editor/blocking_render.gd editor/blocking_dialog.gd editor/characters.gd editor/identity.gd editor/brief.gd → test_blocking test_identity test_projects test_publish
identity · Паспорта и генерация — editor/identity.gd editor/brief.gd editor/characters.gd editor/projects.gd editor/editor.gd → test_identity test_identity_generation test_identity_review test_identity_history test_projects test_publish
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
29 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
