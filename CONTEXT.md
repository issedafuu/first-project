# E4 · Godot 4.8 · Windows x64
Редактор графа, условия и действия, история правок, локальный черновик, предпросмотр по достижимому пути. test_editor.gd проверяет обе ветки, длинный текст, запись и возврат в игру.
Далее E5 — отделить сцену от текста, добавить фон, персонажей и передний план. Начать с теста смены слоёв без утечки состояния. Сохранить работоспособность текстовых сцен, F5/F9 и предпросмотра.
Один черновик, до 50 отмен, поиск пути ограничен 512 шагами. Проверки в Linux без окна. Windows, внешний вид и физический ввод ещё не проверены.
PASS Linux headless · 46a141c0b48dc063
Карта (функция@строка)
main.gd _ready@10 restart@16 refresh@28 button@67 advance@76 quick_save@84 quick_load@87 _unhandled_key_input@97 open_editor@106 → demo.json, editor/editor.tscn, storage.gd, story.gd, validate.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn, main.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
validate.gd check@3 value_type@52
editor/document.gd 16 функций (поиск по имени файла) → storage.gd, story.gd, validate.gd
editor/editor.gd 29 функций (поиск по имени файла) → demo.json, editor/document.gd, main.tscn, validate.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
demo.json bench go_train→train
demo.json train go_left→left, go_right→right
demo.json left END
demo.json right END
