# E3 · Godot 4.8 · Windows x64
Журнал, типы, быстрый слот v1 с резервной копией. Проверка test_save.gd включает обе ветки train, испорченные данные и изменение графа.
Далее E4 — редактор графа с отменой и предпросмотром. Держать черновик отдельно от demo.json и быстрого слота.
Windows, внешний вид и физический ввод ещё не проверены.
PASS Linux headless · a5132ae361bc7509
Карта (функция@строка)
main.gd _ready@8 restart@14 refresh@24 button@58 advance@66 quick_save@74 quick_load@77 _unhandled_key_input@87 → demo.json, storage.gd, story.gd, validate.gd
storage.gd write@4 read@28
story.gd _init@8 options@11 choose@23 status@35 summary@40 choose_id@46 snapshot@53 restore@57 → validate.gd
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
test_save.gd _initialize@8 run@11 → demo.json, main.tscn, storage.gd, story.gd, validate.gd
validate.gd check@3 value_type@52
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
demo.json bench go_train→train
demo.json train go_left→left, go_right→right
demo.json left END
demo.json right END
