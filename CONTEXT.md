# T16 · 3D-площадка
Именованный проект → Персонажи → Задание → 3D-площадка. Шаблоны, позы, камера по глазам, свет, PNG, версии обликов T15. Постановка хранится в identity по ID карточки. См. docs/T16.md и docs/T15.md. Проверка — python tools/context.py --focus blocking.
Далее проверить окна и скорость на Windows, затем склейку на согласованных портретах. T12 — быстрый ввод готов, перенос постановки и непрерывность анимации остаются перед T13. E13 — текстовая версия в assets/story_projects/ne-po-puti.

## Review P2 · независимая полировка на T12 (19af0977)
- Чтение: настройки сохраняют открытый текст и паузу автоперехода; после истории и настроек восстанавливается фокус выбранного ответа, после загрузки — доступного ответа новой сцены.
- Постановка: пыль перрона следует за фоном под Левом, навесом и светом, включая вертикальную панораму; пар чашки сохраняет пропорции при изменении масштаба.
- «Звук и время»: точная перемотка клавишами после Tab (←/→ 0,05 с, Shift 1 с, Home/End), звуковые метки различимы по номеру, времени и названию; полное имя в подсказке.
- Аудит: ближайший воспроизводимый маршрут к закрытому ответу по числу нарушенных условий и длине; недостижимая сцена различает отсутствие входов, закрытые переходы и недостижимые источники.
- Замеры: оба маршрута, направления переходов, фактическое движение восьми слоёв; задержка до следующего тика не равна времени вывода кадра. Проверка tools/test_bench.py, сравнительный запуск tools/measure.py.
Сюжет, ассеты, схема сохранений и авторские этапы не изменены. Windows GUI и E13 открыты. Ветка только для review.

## Review P3 · общая проверка на авторском main dde95c0
- Чтение: Page Down/Up прокручивают длинный текст с перекрытием в строку, не меняя фокус ответа и не делая выбор (игра и отдельный проигрыватель, не меню).
- Постановка: длина и толщина кистевого перехода масштабируются с кадром; исходный кадр 1100×325 неизменён.
- Библиотека: слова имени файла и одной сцены сочетаются; фильтр сохраняет выделение и прослушивание доступного файла.
- Правила: добавление повтора существующих операции и переменной не перезаписывает правило; подсказывает редактирование строки без записи отмены.
- Замер текстур: 3 кадра 1920×1080, 24 повтора; проверка идентичности ресурсов и отрицательный контроль (0/24/24/0 повторов для 0/16/16/0 МиБ). Не FPS или замер GPU/Windows.
Авторские файлы демо сохранены в точности. Это накопительная ветка review, не main. Windows GUI, визуальная оценка и E13 не подтверждены этим циклом.

## База review P4 · T16
15 ранее проверенных улучшений P1–P3 перенесены на авторский T16 (6d1ab16). Это только review: не заменяет авторский этап или результаты Windows-приёмки.

## Review P4 · полировка T16
- История читателя открывается на последней реплике; клавиши прокрутки действуют на журнал, возврат на вкладку сохраняет позицию.
- 3D-площадка возвращает точный исходный ракурс после серии крупных планов двух фигур; правки света/поз остаются. «Общий план» по-прежнему сбрасывает камеру.
- Паспорта: черновые замечания остаются у своего варианта до закрытия окна; принятие или отклонение остаётся явным.
- Аудит показывает несовместимые сравнения одной переменной отдельно от препятствий выбранного пути, не меняя правила и маршруты.
- Выпуск читателя: у ответов экспортируются только id, текст, переход и поддерживаемые правила, дополнительные данные соавторской копии остаются в ней.
Тесты нейтральных сценариев и программных кадров; Windows GUI/EXE, художественная оценка согласованных портретов и E13 не проверены. Сценарий, ассеты и паспорта авторских проектов не изменены. Только review, main не изменён.
PASS Linux headless · ac7e0136373bd39c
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
perf · Профиль — tools/measure.py tools/bench.gd tools/test_bench.py tools/texture_bench.gd tools/test_texture_bench.py tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
25 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
