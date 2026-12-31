# T12 · быстрый ввод диалога
«+ Реплики после сцены» создаёт до 64 карточек с предпросмотром и тремя вариантами переноса постановки. test_writer.gd проверяет разбор, сохранение веток, автоматические переходы и единую отмену.
Далее повторное использование постановки между существующими сценами и непрерывность анимации, затем T13. Windows GUI и E13 открыты.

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
PASS Linux headless · 5621656c2d21ba3f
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
perf · Профиль — tools/measure.py tools/bench.gd tools/test_bench.py tools/texture_bench.gd tools/test_texture_bench.py tools/context.py → test_camera test_frames test_textures
План MASTER_PLAN.md · авторы docs/AUTHORS.md · замеры docs/T5.md
23 тестов Godot + аудит и 2 пути. Поиск также по ID в demo.json.
