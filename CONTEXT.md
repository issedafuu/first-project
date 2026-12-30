# E2 · Godot 4.8 · Windows x64
Готовы ветвление, проверка структуры, говорящий, ID вариантов внутри узла, различение end и blocked, повтор прохождения.
Далее E3 — типы переменных, журнал и версия сохранений. Начать с загрузки обеих веток на train и сверить доступный финал.
Ограничения — проверка структуры после разбора JSON, условия только на равенство. Windows, внешний вид и физический ввод ещё не проверены.
PASS Linux headless · c90c7e9ca71c3612
Карта (функция@строка)
main.gd _ready@8 restart@14 refresh@24 button@48 advance@56 → demo.json, story.gd, validate.gd
story.gd _init@7 options@10 choose@22 status@33 summary@38
test.gd _initialize@3 run@6 → demo.json, main.tscn, story.gd, validate.gd
validate.gd check@3
tools/trace.gd _initialize@3 → demo.json, story.gd, validate.gd
demo.json start go_pocket→pocket, go_bench→bench
demo.json pocket go_train→train
demo.json bench go_train→train
demo.json train go_left→left, go_right→right
demo.json left END
demo.json right END
