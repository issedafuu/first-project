extends ConfirmationDialog

const Schema = preload("res://validate.gd")
const Titles = {
	"if":"Показать, если значение равно",
	"set":"Запомнить после выбора",
	"unless":"Показать, если значение не равно",
	"at_least":"Показать, если не меньше",
	"below":"Показать, если меньше",
	"counter":"Изменить счётчик после выбора"
}
signal applied
var document
var index: int
var adding_rule: bool
var form := VBoxContainer.new()
var operation := OptionButton.new()
var variable := LineEdit.new()
var kind := OptionButton.new()
var input := LineEdit.new()
var limits := HBoxContainer.new()
var lower := SpinBox.new()
var upper := SpinBox.new()
var existing := OptionButton.new()
var error := Label.new()
var note := Label.new()
var types := {}

func _init(doc, edge: int, field: String, key: String, value: Variant):
	document = doc
	index = edge
	adding_rule = field.is_empty()
	title = "Правило перехода"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	dialog_hide_on_ok = false
	form.add_theme_constant_override("separation",8)
	add_child(form)
	for name in Schema.RULES:
		operation.add_item(Titles[name])
	operation.select(Schema.RULES.find(field) if field else Schema.RULES.find("set"))
	operation.disabled = field != ""
	form.add_child(operation)
	variable.placeholder_text = "Имя переменной"
	variable.text = key
	variable.editable = key == ""
	form.add_child(variable)
	for text in ["Да","Нет","Число","Текст"]:
		kind.add_item(text)
	kind.select(0 if value is bool and value else 1 if value is bool else 3 if value is String else 2)
	form.add_child(kind)
	input.text = str(value.by) if field == "counter" else str(value) if kind.selected > 1 else ""
	kind.item_selected.connect(func(i): input.visible = i > 1)
	form.add_child(input)
	for control in [lower,upper]:
		control.min_value = -1000000
		control.max_value = 1000000
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		limits.add_child(control)
	lower.prefix = "От"
	upper.prefix = "До"
	lower.value = value.min if field == "counter" else 0
	upper.value = value.max if field == "counter" else 10
	form.add_child(limits)
	types = document.variable_types()
	existing.fit_to_longest_item = false
	existing.clip_text = true
	existing.visible = key.is_empty() and not types.is_empty()
	existing.item_selected.connect(use_variable)
	form.add_child(existing)
	for label in [note,error]:
		label.custom_minimum_size.x = 385
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		form.add_child(label)
	note.modulate = Color("b0c9d8")
	error.modulate = Color("efbd83")
	operation.item_selected.connect(change_operation)
	change_operation(operation.selected)
	confirmed.connect(commit)
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func change_operation(i: int):
	var field: String = Schema.RULES[i]
	var numeric := field in ["counter","at_least","below"]
	kind.disabled = numeric
	if numeric:
		kind.select(2)
	input.visible = kind.selected > 1
	limits.visible = field == "counter"
	input.placeholder_text = "Изменение, например 1 или −2" if limits.visible else "Значение"
	existing.clear()
	existing.add_item("Выбрать существующую переменную…")
	var keys := types.keys()
	keys.sort()
	for key in keys:
		if not numeric or types[key] == "number":
			existing.add_item(key)
	existing.select(0)
	error.text = ""
	if field == "counter":
		note.text = "До первого изменения счётчик равен нулю. Значение останавливается на границах."
	elif field == "set":
		note.text = "Значение изменится после выбора этого ответа."
	else:
		note.text = "Пока переменная не задана, этот ответ скрыт. Все условия ответа проверяются вместе."

func use_variable(i: int):
	if i == 0:
		return
	variable.text = existing.get_item_text(i)
	var type: String = types[variable.text]
	kind.select(2 if type == "number" else 3 if type == "string" else 0)
	input.visible = kind.selected > 1

func commit():
	var field: String = Schema.RULES[operation.selected]
	var result: Variant = kind.selected == 0
	if kind.selected == 2:
		var number := input.text.strip_edges().replace(",",".").replace("−","-")
		if not number.is_valid_float() or not is_finite(number.to_float()):
			error.text = "Введите число"
			return
		result = number.to_float()
		if field == "counter":
			result = {"by":result,"min":lower.value,"max":upper.value}
			if Schema.rule_type(field,result) == "":
				error.text = "Укажите ненулевой целый шаг до миллиона и границы от меньшей к большей"
				return
	elif kind.selected == 3:
		result = input.text
	var key := variable.text.strip_edges()
	var edge: Dictionary = document.nodes[document.selected].choices[index]
	if adding_rule and edge.get(field,{}).has(key):
		error.text = "У перехода уже есть такое правило для «%s». Чтобы изменить его, нажмите на строку правила." % key
		return
	if field in ["counter","set"] and edge.get("counter" if field == "set" else "set",{}).has(key):
		error.text = "Оставьте одно действие для этой переменной на переходе"
		return
	error.text = document.set_rule(index,field,key,result)
	if error.text.is_empty():
		applied.emit()
		hide()
