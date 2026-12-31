# T3 · свет и вход в кадр
visual/light.gd и visual/effects.gd — локальный источник с привязкой к камере, затемнение краёв, пульсация, вход из чёрного или белого, длительность кисти. test_light.gd проверяет состояние, пропуск, совпадение со шкалой. Рендер окна не проверен.
Далее подключить настройки света и переходов в редакторе и пересобрать Studio. Windows GUI и E13 открыты.
PASS Linux headless · c86552d5c68c8f53
Поиск: python tools/context.py <имя> | --affected <файл> | --brief
main.gd _init@5 verify_release@10 add_tools@13 open_editor@19 → demo.json, editor/editor.tscn, reader/diagnostic.gd, reader/stage.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
validate.gd check@3 value_type@60 → sound/library.gd, visual/picture.gd
editor/animation.gd _init@16 _ready@95 refresh@98 show_frame@122 pause@129 toggle@133 _process@142 → visual/frames.gd
editor/audit.gd _init@21 state_key@67 intern@70 closed_cycles@83 route@128 replay@136 summary@145 → story.gd, validate.gd
editor/catalog.gd 16 функций (поиск по имени файла) → editor/publisher.gd
editor/composer.gd 20 функций (поиск по имени файла) → editor/animation.gd, visual/art.gd, visual/picture.gd
editor/document.gd 19 функций (поиск по имени файла) → editor/audit.gd, storage.gd, validate.gd
editor/editor.gd 36 функций (поиск по имени файла) → demo.json, editor/audit.gd, editor/catalog.gd, editor/composer.gd, editor/document.gd, editor/projects.gd, editor/report.gd, editor/timeline.gd, main.tscn, validate.gd
editor/projects.gd 12 функций (поиск по имени файла) → editor/document.gd, sound/library.gd, storage.gd, visual/picture.gd
editor/publisher.gd available@10 publish@16 remove_staging@83 → editor/audit.gd, editor/projects.gd
editor/report.gd _init@15 show_record@68
editor/ruler.gd _init@21 set_layers@26 xpos@33 seconds@36 has_camera@39 _get_tooltip@42 begin_drag@51 _gui_input@80 _draw@103 → visual/frames.gd
editor/timeline.gd 26 функций (поиск по имени файла) → editor/ruler.gd, sound/library.gd, sound/mixer.gd, visual/picture.gd
reader/diagnostic.gd run@4 exercise@23
reader/menu.gd 13 функций (поиск по имени файла) → reader/profile.gd
reader/profile.gd _init@9 valid@19 configure@29 file@35 occupied@40 write_slot@44 describe@53 transcript@62 → storage.gd
reader/stage.gd 18 функций (поиск по имени файла) → reader/menu.gd, reader/profile.gd, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
reader/standalone.gd prepare@6 _ready@26 verify_release@43 finish_check@65 → reader/stage.gd, validate.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@69 synthesize@84 → prepared/%s.res
sound/mixer.gd 13 функций (поиск по имени файла) → sound/library.gd
tools/audit.gd _initialize@3 → demo.json, editor/audit.gd, storage.gd
tools/bake.gd _initialize@6 → GODOT-NOTICES.txt, prepared, prepared/%s.res, sound/library.gd, visual/art.gd
tools/bench.gd _initialize@4 percentile@7 run@12 → main.tscn
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
Ещё 7. Уточни запрос.
