# После E12 · Godot 4.8
tools/context.py — обратные зависимости, короткий статус, изолированные параллельные прогоны Linux. План T1–T5 в MASTER_PLAN.md.
Далее T1 — разделить user://art и audio для именованных проектов, сохранить совместимость draft.json. Windows GUI и сюжет E13 открыты.

Review стенда: `tools/bench.gd` отличает первый проход каждой ветки от повторов и завершает замер с ошибкой при отклонении от маршрута. См. методику в docs/E12.md.
PASS Linux headless · 88e780f9f35f18ad
Поиск: python tools/context.py <имя> | --affected <файл> | --brief
main.gd 17 функций (поиск по имени файла) → demo.json, editor/editor.tscn, reader/diagnostic.gd, reader/menu.gd, reader/profile.gd, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
validate.gd check@3 value_type@60 → sound/library.gd, visual/picture.gd
editor/audit.gd _init@21 state_key@67 intern@70 closed_cycles@83 route@128 replay@136 summary@145 → story.gd, validate.gd
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 19 функций (поиск по имени файла) → editor/audit.gd, storage.gd, validate.gd
editor/editor.gd 33 функций (поиск по имени файла) → demo.json, editor/audit.gd, editor/composer.gd, editor/document.gd, editor/report.gd, editor/timeline.gd, main.tscn, validate.gd
editor/report.gd _init@15 show_record@68
editor/ruler.gd _init@15 xpos@19 seconds@22 _gui_input@25 _draw@43
editor/timeline.gd 25 функций (поиск по имени файла) → editor/ruler.gd, sound/library.gd, sound/mixer.gd, visual/picture.gd
reader/diagnostic.gd run@4 exercise@23
reader/menu.gd 13 функций (поиск по имени файла) → reader/profile.gd
reader/profile.gd _init@9 valid@19 configure@29 file@35 occupied@40 write_slot@44 describe@53 transcript@62 → storage.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@69 synthesize@84 → prepared/%s.res
sound/mixer.gd 13 функций (поиск по имени файла) → sound/library.gd
tools/audit.gd _initialize@3 → demo.json, editor/audit.gd, storage.gd
tools/bake.gd _initialize@6 → GODOT-NOTICES.txt, prepared, prepared/%s.res, sound/library.gd, visual/art.gd
tools/bench.gd _initialize@9 percentile@12 finish@17 run@24 → main.tscn
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd _draw@11 draw_air@20 draw_steam@31 draw_paint@44
visual/picture.gd 12 функций (поиск по имени файла) → prepared/%s.res, visual/art.gd, visual/effects.gd
demo.json — 6 узлов. Поиск по ID сцены или перехода.
Тесты: test, test_audio, test_audit, test_camera, test_composer, test_editor, test_reader, test_save, test_timeline, test_visual
