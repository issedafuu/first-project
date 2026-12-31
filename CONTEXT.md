# T1 · каталог в редакторе
«Проекты» создаёт, копирует, переименовывает и открывает истории. Переключение изолирует отмену и защищает незаписанные правки. test_projects.gd проверяет также одноимённые файлы и восстановление.
Далее перенос между авторами, затем T2 (самостоятельный проигрыватель). Windows GUI и сюжет E13 открыты.

Ветка review/dot-first-cinema, база b13bce7: пыль перрона привязана к заднику и скрывается за персонажем и навесом. Верхняя засветка, пар в купе и кистевой переход не менялись. test_camera.gd проверяет порядок, движение камеры, перезапуск, переход в купе и пропуск. Графический вывод Windows не проверен.
PASS Linux headless · 0b64a7fbd711ae9f
Поиск: python tools/context.py <имя> | --affected <файл> | --brief
main.gd 17 функций (поиск по имени файла) → demo.json, editor/editor.tscn, reader/diagnostic.gd, reader/menu.gd, reader/profile.gd, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
validate.gd check@3 value_type@60 → sound/library.gd, visual/picture.gd
editor/audit.gd _init@21 state_key@67 intern@70 closed_cycles@83 route@128 replay@136 summary@145 → story.gd, validate.gd
editor/catalog.gd _init@11 rebuild@44 select@59 selected@65 rename_project@68 create@77 make_project@87 request_open@95 confirm_change@104 switch_to@117
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 19 функций (поиск по имени файла) → editor/audit.gd, storage.gd, validate.gd
editor/editor.gd 36 функций (поиск по имени файла) → demo.json, editor/audit.gd, editor/catalog.gd, editor/composer.gd, editor/document.gd, editor/projects.gd, editor/report.gd, editor/timeline.gd, main.tscn, validate.gd
editor/projects.gd _init@12 folder_for@15 title_ok@20 metadata@23 catalog@32 rename@44 references@52 create@73 discard_new@102 → editor/document.gd, sound/library.gd, storage.gd, visual/picture.gd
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
tools/bench.gd _initialize@4 percentile@7 run@12 → main.tscn
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
visual/dialogue.gd _get_minimum_size@4 columns@21 _notification@25
visual/effects.gd attach_station_air@15 redraw_frame@23 _draw@30 draw_air@39 draw_motes@47 draw_steam@54 draw_paint@67
visual/picture.gd 12 функций (поиск по имени файла) → prepared/%s.res, visual/art.gd, visual/effects.gd
demo.json — 6 узлов. Поиск по ID сцены или перехода.
Ещё 1. Уточни запрос.
