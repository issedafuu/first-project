# E5 · Godot 4.8 · Windows x64
Постановка кадра в редакторе и игре, пример с двумя локациями, локальные рисунки, перетаскивание и порядок. test_visual.gd и test_composer.gd.
Далее E6–E7 — камера, движение деталей, прорисовка, пропуск и повторный вход. Сохранить текстовые узлы без shot, F5/F9 и предпросмотр.
Linux headless и проверка растеризованных слоёв на CPU. Полное окно и ввод на Windows не проверены.
PASS Linux headless · 800e037dba77978f
Карта (функция@строка)
main.gd _ready@11 restart@19 refresh@31 button@73 advance@93 quick_save@101 quick_load@104 _unhandled_key_input@114 open_editor@123 → demo.json, editor/editor.tscn, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_composer.gd _initialize@5 run@8 → editor/editor.tscn, visual/picture.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn, main.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
test_visual.gd _initialize@3 run@6 → main.tscn
validate.gd check@3 value_type@55 → visual/picture.gd
editor/composer.gd 15 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 17 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 30 функций (поиск по имени файла) → demo.json, editor/composer.gd, editor/document.gd, main.tscn, validate.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/picture.gd legal@10 check@17 number_between@37 _init@40 layers@46 present@49 add_art@67 arrange@84 → visual/art.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
Ещё 4. Уточни запрос.
