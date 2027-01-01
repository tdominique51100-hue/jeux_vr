class_name Choice
extends Button
## Choix dans une liste : un bouton ouvre une fenêtre à grandes cases.
## Remplace OptionButton, dont le menu ignore l'appui dès que le doigt glisse de quelques points.
signal item_selected(i: int)
var heading := ""
var items: Array = []      ## [nom, explication, prix] ; seul le nom est obligatoire
var selected := -1

static func make(head: String, list: Array, cur: int, h := 48) -> Choice:
	var c := Choice.new()
	c.heading = head
	c.items = list.map(func(x): return x if x is Array else [x])
	c.custom_minimum_size.y = h
	c.alignment = HORIZONTAL_ALIGNMENT_LEFT
	c.clip_text = true
	c.mouse_filter = MOUSE_FILTER_PASS
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	var mark := UI.label("▾", 20, UI.DIM)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_child(UI.place(mark, [1, 0, 1, 1], [-34, 0, -10, 0]))
	c.pressed.connect(c.open)
	c.select(cur)
	return c

func select(i: int) -> void:
	selected = clampi(i, 0, items.size() - 1)
	var x: Array = items[selected]
	text = x[0] + ("  " + x[2] if x.size() > 2 and x[2] != "" else "")

func open() -> void:
	# la fenêtre se pose sur l'écran en cours, ou sur le mode photo qui le recouvre
	var host: Node = self
	while host.get_parent() is Control and host != Game.current and not host is Photo: host = host.get_parent()
	var v := UI.vbox(7)
	var veil: Array = [null]
	var tall := false
	for i in items.size():
		var x: Array = items[i]
		var note: String = x[1] if x.size() > 1 else ""
		tall = tall or note != ""
		var on := i == selected
		var b := UI.button("" if note != "" else x[0], func(): _take(i, veil[0]), on, 70 if note != "" else 54)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if note != "": UI.two_lines(b, x[0], note, x[2] if x.size() > 2 else "", on)
		v.add_child(b)
	var sc := UI.scroll(v)
	sc.custom_minimum_size.y = minf(items.size() * (77.0 if tall else 61.0), 470.0)
	veil[0] = UI.dialog(host, heading, sc, [["Fermer", Callable()]], 620)
	# toucher à côté ferme ; à l'appui seulement, le lâcher qui a ouvert la fenêtre arrive aussi ici
	(veil[0] as Control).get_child(0).mouse_filter = MOUSE_FILTER_IGNORE
	(veil[0] as Control).gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: veil[0].queue_free())

func _take(i: int, veil: Control) -> void:
	veil.queue_free()
	if i == selected: return
	select(i)
	item_selected.emit(i)
