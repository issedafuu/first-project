# E5 · Godot 4.8 · Windows x64
Слои shot, два места действия и раздельная компоновка текста. test_visual.gd проверяет смену сцены, очистку и загрузку.
Далее E5 — дать автору выбирать слои, импортировать рисунки и менять расположение персонажей. Сохранить старые узлы без shot.
Linux headless, рендер векторных слоёв на CPU. Полное окно и ввод на Windows не проверены.
PASS Linux headless · 243c75aec3bc5a6c
Карта (функция@строка)
main.gd _ready@11 restart@19 refresh@31 button@73 advance@93 quick_save@101 quick_load@104 _unhandled_key_input@114 open_editor@123 → demo.json, editor/editor.tscn, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn, main.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
test_visual.gd _initialize@3 run@6 → main.tscn
validate.gd check@3 value_type@55 → visual/picture.gd
editor/document.gd 16 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 29 функций (поиск по имени файла) → demo.json, editor/document.gd, main.tscn, validate.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/picture.gd legal@10 check@17 number_between@35 _init@38 layers@44 present@47 add_art@65 arrange@81 → visual/art.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
demo.json bench go_train→train
demo.json train go_left→left, go_right→right
Ещё 2. Уточни запрос.
