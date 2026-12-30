extends RefCounted

# A previous file survives replacement, including an interruption between renames.
static func write(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return false
	var body := JSON.stringify(data, "", false, true)
	file.store_string(body)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or FileAccess.get_file_as_string(tmp) != body:
		return false
	var backup := path + ".bak"
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
			return false
		if DirAccess.rename_absolute(path, backup) != OK:
			return false
	if DirAccess.rename_absolute(tmp, path) == OK:
		return true
	if FileAccess.file_exists(backup):
		DirAccess.rename_absolute(backup, path)
	return false

static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return null
	return json.data
