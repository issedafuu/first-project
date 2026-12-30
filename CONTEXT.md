# E4 · Godot 4.8 · Windows x64
Редактор графа, отмена/повтор, черновик, предпросмотр по достижимому пути. test_editor.gd проверяет обе ветки и запись/открытие.
Далее E4 — управление условиями выбора, защита от потери правок, проверка длинных сцен.
Тесты в Linux без окна. Windows и ввод на реальном ПК ещё не проверены.
PASS Linux headless · 18084b8aa74aa30d
Карта (функция@строка)
main.gd _ready@10 restart@16 refresh@26 button@64 advance@72 quick_save@80 quick_load@83 _unhandled_key_input@93 → demo.json, editor/editor.tscn, storage.gd, story.gd, validate.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_editor.gd _initialize@5 run@8 → demo.json, editor/editor.tscn
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
validate.gd check@3 value_type@52
editor/document.gd _init@14 _snapshot@18 _begin@21 undo@30 replace@41 add_node@46 move@55 remove_node@59 edit@71 link@81 unlink@98 save_to@105 open_from@115 preview@134 → storage.gd, story.gd, validate.gd
editor/editor.gd action@23 label_at@30 _ready@36 report@68 draw_all@72 short@107 pick@110 moved@115 connect_cards@119 inspect_scene@125 target_row@163 update@181 unlink@187 remove_scene@191 undo@197 add_scene@201 blank@208 reset_demo@212 save_doc@216 open_doc@220 play_selected@227 play@230 close_preview@255 → demo.json, editor/document.gd, main.tscn, validate.gd
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
demo.json bench go_train→train
demo.json train go_left→left, go_right→right
demo.json left END
demo.json right END
