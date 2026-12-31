# E7 · Godot 4.8 · Windows x64
E5–E7 — слои, локальный импорт, панорама, прорисовка и детали. Проверки test_visual.gd, test_composer.gd, test_camera.gd. Загрузка v1 показывает конечный кадр.
Далее E8 — звук. Отделить аудио игры от предпросмотра, проверить непрерывность на стыках и очистку при повторном входе. Личные файлы держать в user://. Таймлайн E9 отдельно.
Linux headless и проверка композиции на CPU. Полное окно, анимация на GPU и ввод на Windows не проверены.
PASS Linux headless · b9162b1f343b9c27
Карта (функция@строка)
main.gd _ready@11 restart@19 refresh@31 button@73 advance@93 quick_save@101 quick_load@104 _unhandled_key_input@116 open_editor@131 → demo.json, editor/editor.tscn, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_camera.gd _initialize@5 run@8 → main.tscn, visual/picture.gd
test_composer.gd _initialize@5 run@8 → editor/editor.tscn, visual/picture.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn, main.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
test_visual.gd _initialize@3 run@6 → main.tscn
validate.gd check@3 value_type@55 → visual/picture.gd
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 17 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 30 функций (поиск по имени файла) → demo.json, editor/composer.gd, editor/document.gd, main.tscn, validate.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd _draw@11 draw_air@20 draw_steam@31 draw_paint@44
visual/picture.gd 12 функций (поиск по имени файла) → visual/art.gd, visual/effects.gd
Ещё 6. Уточни запрос.
