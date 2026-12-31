extends Container

# Keep the dialogue order stable for keyboard navigation and reflow long lines.
func _get_minimum_size() -> Vector2:
	if get_child_count() < 3:
		return Vector2(0,100)
	var left := 0.0
	var right := 0.0
	var footer := 0.0
	for i in get_child_count():
		var item := get_child(i) as Control
		var h := item.get_combined_minimum_size().y + 10
		if i < 2:
			left += h
		elif item is HBoxContainer:
			footer = h + 6
		else:
			right += h
	return Vector2(830, maxf(left,right)+footer+30)

func columns() -> Vector2:
	var w := maxf(size.x, 830) - 142
	return Vector2(w*.63, w*.37)

func _notification(what):
	if what != NOTIFICATION_SORT_CHILDREN:
		return
	var widths := columns()
	var left := 20.0
	var right := 20.0
	for i in get_child_count():
		var item := get_child(i) as Control
		var h := item.get_combined_minimum_size().y
		if i < 2:
			fit_child_in_rect(item, Rect2(48,left,widths.x,h))
			left += h + 10
		elif item is HBoxContainer:
			fit_child_in_rect(item, Rect2(48,maxf(left,right)+6,size.x-96,h))
		else:
			fit_child_in_rect(item, Rect2(94+widths.x,right,widths.y,h))
			right += h + 10
	update_minimum_size()
