extends AcceptDialog

const Media = preload("res://editor/media.gd")
var editor
var assets := []
var files := ItemList.new()
var query := LineEdit.new()
var group := OptionButton.new()
var preview := TextureRect.new()
var listen := Button.new()
var audio := AudioStreamPlayer.new()
var summary := Label.new()
var info := Label.new()
var scenes := OptionButton.new()
var jump: Button
var replacements := OptionButton.new()
var replace_btn: Button
var current := {}
var words := PackedStringArray()
const NO_MATCH := -2
const FILE_MATCH := -1

func _init(host):
	editor = host
	title = "Библиотека · " + editor.project_title
	ok_button_text = "Закрыть"
	add_child(audio)
	audio.finished.connect(stop)
	visibility_changed.connect(func():
		if not visible:
			stop()
			queue_free())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	query.placeholder_text = "Слова из имени файла и сцены"
	query.clear_button_enabled = true
	query.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	query.text_changed.connect(func(_value): filter())
	top.add_child(query)
	for text in ["Все файлы","Рисунки","Звуки","Отсутствуют","Без ссылок"]:
		group.add_item(text)
	group.item_selected.connect(func(_index): filter())
	top.add_child(group)
	editor.action(top,"Импорт…",choose_files)
	editor.action(top,"Обновить",refresh)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	files.custom_minimum_size = Vector2(365,320)
	files.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	files.item_selected.connect(select)
	row.add_child(files)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 370
	row.add_child(side)
	var backdrop := ColorRect.new()
	backdrop.color = Color("101520")
	backdrop.custom_minimum_size = Vector2(370,158)
	side.add_child(backdrop)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backdrop.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	listen.text = "▶ Прослушать"
	listen.pressed.connect(toggle)
	backdrop.add_child(listen)
	listen.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.add_child(summary)
	option_row(side,scenes)
	jump = editor.action(side,"Перейти к выбранной сцене",locate)
	option_row(side,replacements)
	replace_btn = editor.action(side,"Заменить во всех сценах",confirm_relink)
	info.custom_minimum_size = Vector2(680,45)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(info)
	refresh()

func option_row(parent: Control, menu: OptionButton):
	menu.fit_to_longest_item = false
	menu.clip_text = true
	parent.add_child(menu)

func refresh():
	var previous: String = current.get("ref","")
	assets = Media.inventory(editor.doc.nodes,editor.asset_root)
	filter(previous)

# Words may span the filename and one scene caption, but not unrelated scenes.
# A nonnegative result is the matching usage to show in the scene picker.
func matched_scene(item: Dictionary, preferred := -1) -> int:
	var name: String = item.file.to_lower()
	var remaining := PackedStringArray()
	for word in words:
		if not name.contains(word):
			remaining.append(word)
	if remaining.is_empty():
		return FILE_MATCH
	var first := NO_MATCH
	for i in item.scenes.size():
		var caption: String = editor.doc.caption(item.scenes[i]).to_lower()
		var matches := true
		for word in remaining:
			if not caption.contains(word):
				matches = false
				break
		if matches:
			if preferred < 0 or i == preferred:
				return i
			if first == NO_MATCH:
				first = i
	return first

func select_matching_scene():
	var match_index := matched_scene(current,scenes.selected)
	if match_index >= 0:
		scenes.select(match_index)

func filter(previous := ""):
	if previous.is_empty():
		previous = current.get("ref","")
	files.clear()
	var index_to_select := 0
	words = query.text.to_lower().replace("\t"," ").split(" ",false)
	var missing := 0
	for item in assets:
		if item.missing:
			missing += 1
		if not [true,item.kind == "art",item.kind == "audio",item.missing,item.scenes.is_empty()][group.selected]:
			continue
		if matched_scene(item) == NO_MATCH:
			continue
		var prefix := "Нет файла" if item.missing else "Рисунок" if item.kind == "art" else "Звук"
		var index := files.add_item("%s   ·   %s" % [prefix,item.file])
		files.set_item_metadata(index,item)
		if item.ref == previous:
			index_to_select = index
		if item.missing:
			files.set_item_custom_fg_color(index,Color("ffb597"))
	info.text = "Видно %d из %d. Отсутствует %d. Встроенные материалы не требуют копирования." % [files.item_count,assets.size(),missing]
	if files.item_count:
		files.select(index_to_select)
		files.ensure_current_is_visible()
		if not is_same(current,files.get_item_metadata(index_to_select)):
			select(index_to_select)
		else:
			select_matching_scene()
	else:
		clear_preview()

func clear_preview():
	stop()
	audio.stream = null
	preview.texture = null
	listen.hide()
	summary.text = "Нет подходящих файлов"
	current = {}
	scenes.clear()
	replacements.clear()
	jump.disabled = true
	replace_btn.disabled = true

func select(index: int):
	clear_preview()
	current = files.get_item_metadata(index)
	for id in current.scenes:
		scenes.add_item(editor.doc.caption(id))
		scenes.set_item_metadata(scenes.item_count-1,id)
	select_matching_scene()
	jump.disabled = current.scenes.is_empty()
	if jump.disabled:
		scenes.add_item("Нет ссылок в сценарии")
	replacements.add_item("Выберите замену…")
	for item in assets:
		if not item.missing and item.kind == current.kind and item.file != current.file:
			replacements.add_item(item.file)
			replacements.set_item_metadata(replacements.item_count-1,item.file)
	replace_btn.disabled = jump.disabled or replacements.item_count == 1
	var path: String = editor.asset_root.path_join(current.ref)
	var description := "Нет файла на диске"
	if not current.missing:
		description = "Не удалось прочитать файл"
		if current.kind == "art":
			var image := Image.load_from_file(path)
			if image and not image.is_empty():
				description = "%d × %d" % [image.get_width(),image.get_height()]
				if image.get_width() > 740 or image.get_height() > 316:
					var factor := minf(740.0/image.get_width(),316.0/image.get_height())
					image.resize(maxi(1,roundi(image.get_width()*factor)),maxi(1,roundi(image.get_height()*factor)))
				preview.texture = ImageTexture.create_from_image(image)
		else:
			audio.stream = Media.Audio.decode(path)
			if audio.stream:
				description = "%.2f с" % audio.stream.get_length()
				listen.show()
	summary.text = "%s   ·   Сцен %d" % [description,current.scenes.size()]

func stop():
	audio.stop()
	listen.text = "▶ Прослушать"

func toggle():
	if audio.playing:
		stop()
	elif audio.stream:
		audio.play()
		listen.text = "Стоп"

func locate():
	if not jump.disabled:
		editor.locate(scenes.get_item_metadata(scenes.selected))
		hide()

func confirm_relink():
	if replacements.selected <= 0:
		replace_selected()
		return
	var prompt := ConfirmationDialog.new()
	prompt.title = "Подтвердите замену во всех указанных сценах"
	prompt.ok_button_text = "Заменить"
	prompt.cancel_button_text = "Отмена"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(510,220)
	for id in current.scenes:
		list.add_item(editor.doc.caption(id))
	prompt.add_child(list)
	prompt.confirmed.connect(replace_selected)
	prompt.visibility_changed.connect(func():
		if not prompt.visible:
			prompt.queue_free())
	add_child(prompt)
	prompt.popup_centered()

func replace_selected():
	if replacements.selected <= 0:
		info.text = "Выберите файл того же типа. При необходимости импортируйте его."
		return
	var file: String = replacements.get_item_metadata(replacements.selected)
	var problem := Media.relink(editor.doc,editor.asset_root,current.ref,file)
	if problem:
		info.text = problem
		return
	editor.draw_all("Ссылки обновлены. «Отмена» вернёт предыдущие.")
	refresh()
	info.text = "Используется " + file + ". Исходные файлы сохранены. Изменение можно отменить."

func choose_files():
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	picker.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.wav, *.mp3, *.ogg","Рисунки и звук")
	add_child(picker)
	picker.files_selected.connect(import_files)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.8)

func import_files(paths: PackedStringArray):
	var media := Media.new()
	var failed := PackedStringArray()
	for path in paths:
		var id := ""
		if Media.Audio.path_ok(path.get_file()):
			id = Media.Audio.import_file(path,editor.asset_root.path_join("audio/"))
		else:
			id = media.import_art(path,editor.asset_root.path_join("art/"))
		if id == "":
			failed.append(path.get_file())
	refresh()
	info.text = "Импортировано %d из %d" % [paths.size()-failed.size(),paths.size()]
	if not failed.is_empty():
		info.text += ". Проверьте " + ", ".join(failed).left(80)
