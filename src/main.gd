extends Node
## Point d'entrée : lance le serveur dédié (`-- --server`) ou le jeu.


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--server" in args or OS.has_feature("dedicated_server"):
		var server := NetServer.new()
		server.name = "Server"
		add_child(server)
		if server.start(_int_arg(args, "--port", Protocol.DEFAULT_PORT)) != OK:
			get_tree().quit(1)
		return
	var game := GameClient.new()
	game.name = "Game"
	add_child(game)


func _int_arg(args: PackedStringArray, key: String, fallback: int) -> int:
	for arg in args:
		if arg.begins_with(key + "=") and arg.get_slice("=", 1).is_valid_int():
			return arg.get_slice("=", 1).to_int()
	return fallback
