# E8 · Godot 4.8 · Windows x64
Микшер музыки, двух фоновых дорожек и событий. test_audio.gd проверяет сигнал, затухания, паузу редактора, повтор, загрузку. Демо содержит только шумовые эффекты.
Далее — импорт звука в редакторе и шкала E9. При закрытии предпросмотра освобождать все голоса, не повторять разовые события при F9.
Тесты Linux headless, аудиодрайвер Dummy. Windows и прослушивание на устройстве ещё не проверены.
PASS Linux headless · 8c775092e0767323
Карта (функция@строка)
main.gd _ready@13 restart@25 refresh@38 button@89 advance@109 quick_save@117 quick_load@120 _unhandled_key_input@134 open_editor@149 → demo.json, editor/editor.tscn, sound/mixer.gd, storage.gd, story.gd, validate.gd, visual/dialogue.gd, visual/picture.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_audio.gd _initialize@5 run@8 → main.tscn, sound/library.gd
test_camera.gd _initialize@5 run@8 → main.tscn, visual/picture.gd
test_composer.gd _initialize@5 run@8 → editor/editor.tscn, visual/picture.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn, main.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
test_visual.gd _initialize@3 run@6 → main.tscn
validate.gd check@3 value_type@58 → sound/library.gd, visual/picture.gd
editor/composer.gd 19 функций (поиск по имени файла) → visual/art.gd, visual/picture.gd
editor/document.gd 17 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 30 функций (поиск по имени файла) → demo.json, editor/composer.gd, editor/document.gd, main.tscn, validate.gd
sound/library.gd path_ok@10 range_ok@13 valid_clip@16 check@25 decode@41 stream_for@50 import_file@68 synthesize@83
sound/mixer.gd 12 функций (поиск по имени файла) → sound/library.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
visual/art.gd svg@77 raster@121
Ещё 9. Уточни запрос.
