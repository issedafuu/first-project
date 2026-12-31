# T15.6 · карта кожи и поворот портрета
«Персонажи → Облики → Закрепить лицо… → Карта кожи…». Проекция анфаса с учётом глубины, отдельный PNG по ракурсу роли или T16, перенос фактуры видимого участка в копию, подсказка по меткам. Сверка каждой роли обязательна. См. docs/T15.md, docs/IDENTITY_ACCEPTANCE.md, docs/T16.md. Проверка — python tools/context.py --focus skin и --verify.
Далее серия с утверждёнными портретами в разных ракурсах и свете, проверка окон Windows и обмен между авторами. Внешний генератор может изменить детали. T12 выполнен. T13–T14 отложены. E13 — текстовая версия в assets/story_projects/ne-po-puti.

## Review P5 · накопительная полировка поверх авторского 75958bb
Сохранены проверенные улучшения P1–P4 всех пяти направлений; фильтрация полей выбора при выпуске теперь покрыта авторским publisher.gd, сохранён регрессионный тест. Без изменений сценария, демо, ассетов, паспортов и main.
- Чтение: печать реплики и таймер авто не тратят время при переключении приложения.
- Постановка: привязка крупного плана к глазам удерживается при правке фигуры; ручная камера освобождает её.
- Редактор: в сравнении обликов стрелки двигают только верхний слой на 1 пиксель, Shift на 10; черновики замечаний сохранены.
- Аудит: среди пяти примеров входящих связей недостижимой карточки первыми идут достижимые источники с закрытыми ответами.
- Надёжность: ясно разделены передача соавтору и выпуск читателя; нейтральная проверка обеих оценок кадров, импорта и отсутствия книги в выпуске.
Проверки Godot 4.8 Linux headless; Windows GUI/EXE, художественные материалы и E13 не проверялись.
PASS Linux headless · e78a74ab1d3d54ea
python tools/context.py <имя> | --focus <модуль> | --affected <файл> | --brief
skin · Кожа и ракурсы — editor/skin.gd editor/skin_dialog.gd editor/face_dialog.gd editor/face_canvas.gd editor/identity.gd editor/brief.gd editor/characters.gd → test_skin test_face test_identity_generation test_identity_history test_identity_review test_blocking test_publish
face · Портреты и сверка лиц — editor/face.gd editor/face_canvas.gd editor/face_dialog.gd editor/identity.gd editor/brief.gd editor/characters.gd → test_face test_identity test_identity_generation test_identity_review test_identity_history test_blocking test_projects test_publish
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
perf · Профиль — tools/measure.py tools/bench.gd tools/test_bench.py tools/texture_bench.gd tools/test_texture_bench.py tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
31 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
