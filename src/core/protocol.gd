class_name Protocol
extends RefCounted
## Constantes et outils partagés par le client et le serveur.
## Les messages sont des dictionnaires JSON avec un champ "t" (type).

const VERSION := 1
const DEFAULT_PORT := 7777
const MAX_MESSAGE_BYTES := 4096
const MAX_NAME_LENGTH := 16


## Lit un entier dans un message non fiable (le JSON ne connaît que les flottants).
static func int_of(msg: Dictionary, key: String, fallback := -999) -> int:
	var value: Variant = msg.get(key)
	if value is int:
		return value
	if value is float and is_finite(value) and absf(value) < 1e6 and value == floorf(value):
		return int(value)
	return fallback


static func text_of(msg: Dictionary, key: String) -> String:
	var value: Variant = msg.get(key)
	return value if value is String else ""


static func clean_name(raw: String) -> String:
	var text := raw.strip_escapes().strip_edges().left(MAX_NAME_LENGTH)
	return text if text != "" else "Capitaine"


## Renvoie le dictionnaire décodé, ou un dictionnaire vide si le texte est invalide.
static func decode(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	return _whole_numbers(json.data)


## JSON transforme tous les nombres en flottants : on remet les entiers.
static func _whole_numbers(value: Variant) -> Variant:
	if value is float and absf(value) < 1e6 and value == floorf(value):
		return int(value)
	if value is Array:
		return value.map(_whole_numbers)
	if value is Dictionary:
		for key: Variant in value:
			value[key] = _whole_numbers(value[key])
	return value
