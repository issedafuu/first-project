# E11 · Godot 4.8 · Windows x64
E10 — чтение, слоты и история. E11 — проверка состояний из редактора и tools/audit.gd. test_reader.gd и test_audit.gd. Демо содержит 6 сцен, 7 состояний и 2 финала.
Далее E12 — измерить запуск и память, проверить доступность шаблонов Windows x64 для Godot 4.8, настроить экспорт. Не включать личные черновики и user://. Сверить MASTER_PLAN.md.
Linux headless. Полноценная сборка и ввод на Windows ещё не проверены.
PASS Linux headless · d60174205a0ed790
Карта (функция@строка)
main.gd 17 функций (поиск по имени файла) → demo.json, editor/editor.tscn, reader/menu.gd, reader/profile.gd, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
validate.gd check@3 value_type@60 → sound/library.gd, visual/picture.gd
editor/audit.gd _init@21 state_key@67 intern@70 closed_cycles@83 route@128 replay@136 summary@145 → story.gd, validate.gd
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 19 функций (поиск по имени файла) → editor/audit.gd, storage.gd, validate.gd
editor/editor.gd 33 функций (поиск по имени файла) → demo.json, editor/audit.gd, editor/composer.gd, editor/document.gd, editor/report.gd, editor/timeline.gd, main.tscn, validate.gd
editor/report.gd _init@15 show_record@68
editor/ruler.gd _init@15 xpos@19 seconds@22 _gui_input@25 _draw@43
editor/timeline.gd 25 функций (поиск по имени файла) → editor/ruler.gd, sound/library.gd, sound/mixer.gd, visual/picture.gd
reader/menu.gd 13 функций (поиск по имени файла) → reader/profile.gd
reader/profile.gd _init@9 valid@19 configure@29 file@35 occupied@40 write_slot@44 describe@53 transcript@62 → storage.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@68 synthesize@83
sound/mixer.gd 13 функций (поиск по имени файла) → sound/library.gd
tools/audit.gd _initialize@3 → demo.json, editor/audit.gd, storage.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd _draw@11 draw_air@20 draw_steam@31 draw_paint@44
visual/picture.gd 12 функций (поиск по имени файла) → visual/art.gd, visual/effects.gd
demo.json — 6 узлов. Поиск по ID сцены или перехода.
Тесты: test, test_audio, test_audit, test_camera, test_composer, test_editor, test_reader, test_save, test_timeline, test_visual
