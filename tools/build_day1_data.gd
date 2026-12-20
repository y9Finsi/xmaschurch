extends SceneTree

## Карточки из Confession Studio — единственный источник данных Дня 1.
## godot --headless --path . --script res://tools/build_day1_data.gd
## После экспорта переимпортируйте .dialogue в редакторе.
const CARDS := "res://data/confessions/"
const EXPORTER := preload("res://scripts/confession_exporter.gd")


func _init() -> void:
	var failed := false
	for file in DirAccess.get_files_at(CARDS):
		if not file.ends_with(".tres"):
			continue
		var card := load(CARDS + file) as ConfessionData
		if not card:
			push_error("Не удалось прочитать карточку: " + file)
			failed = true
			continue
		if card.day != 1:
			continue
		var path := "res://data/dialogues/%s.dialogue" % card.id
		var err := EXPORTER.export_dialogue(card, path)
		if err != OK:
			push_error("Ошибка экспорта %s: %d" % [path, err])
			failed = true
	quit(1 if failed else 0)
