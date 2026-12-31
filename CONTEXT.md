# E9 · Godot 4.8 · Windows x64
E8–E9 — независимый микшер и шкала. test_audio.gd проверяет выходной сигнал и стыки, test_timeline.gd сверяет шкалу и проигрыватель. F9 перезапускает фон без разовых эффектов.
Далее E10 — именованные слоты поверх v1, история реплик, настройки чтения и клавиатура. Сохранить F5/F9, паузу игры и изоляцию предпросмотра. E11 — обход ветвей.
Linux headless, захват микшера Dummy. Windows, вывод на колонки и живой ввод ещё не проверены.
PASS Linux headless · 80e160fa10326973
Карта (функция@строка)
main.gd _ready@13 restart@25 refresh@38 button@89 advance@109 quick_save@117 quick_load@120 _unhandled_key_input@134 open_editor@149 → demo.json, editor/editor.tscn, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
validate.gd check@3 value_type@58 → sound/library.gd, visual/picture.gd
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 18 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 31 функций (поиск по имени файла) → demo.json, editor/composer.gd, editor/document.gd, editor/timeline.gd, main.tscn, validate.gd
editor/ruler.gd _init@15 xpos@19 seconds@22 _gui_input@25 _draw@43
editor/timeline.gd 25 функций (поиск по имени файла) → editor/ruler.gd, sound/library.gd, sound/mixer.gd, visual/picture.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@68 synthesize@83
sound/mixer.gd 13 функций (поиск по имени файла) → sound/library.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd _draw@11 draw_air@20 draw_steam@31 draw_paint@44
visual/picture.gd 12 функций (поиск по имени файла) → visual/art.gd, visual/effects.gd
demo.json — 6 узлов. Поиск по ID сцены или перехода.
Ещё 1. Уточни запрос.
