# WHAT: Replace external authentication and relay calls during menu acceptance checks.
# HOW: Preserve NetworkManager signals while recording submissions without HTTP or socket activity.
extends "res://scripts/autoload/network_manager.gd"

var submitted: Array = []
var relay_users: Array = []

func _ready():
	pass

func _process(_delta):
	pass

func login_user(username: String, password: String):
	submitted.append([username, password])

func connect_to_relay(username: String):
	relay_users.append(username)
