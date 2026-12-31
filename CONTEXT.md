# T2 · разделение режимов
reader/stage.gd — общий показ. main.gd подключает редактор и демо. reader/standalone.tscn читает novel/ рядом с EXE, тестируется test_standalone.gd.
Пакет редактора AMD64 (64 записи) прошёл RELEASE_OK Linux. Далее сборка чистого проигрывателя, экспорт из интерфейса и проверка состава и запуска. Windows GUI и E13 открыты.

## Review · пять независимых улучшений Dot
Клавиатурная перемотка шкалы (d01eaaa); точный свидетель закрытого выбора (1a4e384); сохранение прогресса чтения и автопаузы (6235be7, перенос main.gd → reader/stage.gd после T2); две проверяемые трассы бенчмарка (71e92bc); пыль за персонажами (84e420e). Сценарий, main и материалы авторов не изменены. Windows GUI не проверен.
PASS Linux headless · 5511a2739a584989
Поиск: python tools/context.py <имя> | --affected <файл> | --brief
main.gd _init@5 verify_release@10 add_tools@13 open_editor@19 → demo.json, editor/editor.tscn, reader/diagnostic.gd, reader/stage.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
validate.gd check@3 value_type@60 → sound/library.gd, visual/picture.gd
editor/audit.gd _init@21 closest_witness@75 state_key@93 intern@96 closed_cycles@109 route@154 replay@162 summary@171 → story.gd, validate.gd
editor/catalog.gd 14 функций (поиск по имени файла)
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 19 функций (поиск по имени файла) → editor/audit.gd, storage.gd, validate.gd
editor/editor.gd 36 функций (поиск по имени файла) → demo.json, editor/audit.gd, editor/catalog.gd, editor/composer.gd, editor/document.gd, editor/projects.gd, editor/report.gd, editor/timeline.gd, main.tscn, validate.gd
editor/projects.gd 12 функций (поиск по имени файла) → editor/document.gd, sound/library.gd, storage.gd, visual/picture.gd
editor/report.gd _init@15 show_record@68
editor/ruler.gd _init@16 xpos@25 seconds@28 _gui_input@31 _draw@63
editor/timeline.gd 25 функций (поиск по имени файла) → editor/ruler.gd, sound/library.gd, sound/mixer.gd, visual/picture.gd
reader/diagnostic.gd run@4 exercise@23
reader/menu.gd 13 функций (поиск по имени файла) → reader/profile.gd
reader/profile.gd _init@9 valid@19 configure@29 file@35 occupied@40 write_slot@44 describe@53 transcript@62 → storage.gd
reader/stage.gd 18 функций (поиск по имени файла) → reader/menu.gd, reader/profile.gd, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
reader/standalone.gd prepare@6 _ready@26 verify_release@43 → reader/stage.gd, validate.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@69 synthesize@84 → prepared/%s.res
sound/mixer.gd 13 функций (поиск по имени файла) → sound/library.gd
tools/audit.gd _initialize@3 → demo.json, editor/audit.gd, storage.gd
tools/bake.gd _initialize@6 → GODOT-NOTICES.txt, prepared, prepared/%s.res, sound/library.gd, visual/art.gd
tools/bench.gd _initialize@9 percentile@12 finish@17 run@24 → main.tscn
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd attach_station_air@15 redraw_frame@23 _draw@30 draw_air@39 draw_motes@47 draw_steam@54 draw_paint@67
Ещё 3. Уточни запрос.
