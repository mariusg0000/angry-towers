extends Node

# NetworkManager.gd - Gestionare conexiune selectivă (Relay sau Local) și Autentificare

signal login_success(username, token)
signal login_failed(error_message)
signal register_success()
signal register_failed(error_message)

var socket = WebSocketPeer.new()
var http_request: HTTPRequest

var is_connected_to_server = false
var current_mode = "OFFLINE" # "OFFLINE", "RELAY", "LOCAL_HOST"

var jwt_token = ""
var current_username = ""

func _ready():
	print("NetworkManager: Initializat în mod OFFLINE.")
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_http_request_completed)

# --- Autentificare HTTP ---

func register_user(username: String, password: String):
	var url = Constants.MASTER_SERVER_URL + Constants.ENDPOINT_REGISTER
	var headers = ["Content-Type: application/json"]
	var body = JSON.stringify({"username": username, "password": password})
	
	http_request.request(url, headers, HTTPClient.METHOD_POST, body)
	# Stocăm acțiunea pentru a ști cum să procesăm răspunsul
	http_request.set_meta("action", "register")

func login_user(username: String, password: String):
	var url = Constants.MASTER_SERVER_URL + Constants.ENDPOINT_LOGIN
	var headers = ["Content-Type: application/json"]
	var body = JSON.stringify({"username": username, "password": password})
	
	http_request.request(url, headers, HTTPClient.METHOD_POST, body)
	http_request.set_meta("action", "login")

func _on_http_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray):
	var action = http_request.get_meta("action")
	var response_text = body.get_string_from_utf8()
	var json = JSON.new()
	json.parse(response_text)
	var data = json.get_data()
	
	if response_code == 200:
		if action == "register":
			register_success.emit()
		elif action == "login":
			jwt_token = data.get("access_token", "")
			current_username = data.get("username", "")
			login_success.emit(current_username, jwt_token)
	else:
		var error_msg = "Eroare necunoscută"
		if data and typeof(data) == TYPE_DICTIONARY and data.has("detail"):
			error_msg = data["detail"]
			
		if action == "register":
			register_failed.emit(error_msg)
		elif action == "login":
			login_failed.emit(error_msg)

# --- Conexiune Relay ---

func connect_to_relay(username: String):
	current_mode = "RELAY"
	var url = Constants.MASTER_WS_URL + Constants.ENDPOINT_LOBBY + username
	var err = socket.connect_to_url(url)
	if err != OK:
		print("NetworkManager: Eroare la conectare Relay: ", err)
		return
	print("NetworkManager: Conectare la Relay pentru ", username)

func _process(_delta):
	if current_mode == "OFFLINE":
		return
		
	socket.poll()
	var state = socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_OPEN:
		if not is_connected_to_server:
			is_connected_to_server = true
			print("NetworkManager: Conexiune Relay stabilită!")
		
		while socket.get_available_packet_count() > 0:
			var packet = socket.get_packet()
			_handle_message(packet.get_string_from_utf8())
			
	elif state == WebSocketPeer.STATE_CLOSED:
		if is_connected_to_server:
			is_connected_to_server = false
			print("NetworkManager: Conexiune Relay închisă.")
			current_mode = "OFFLINE"

func _handle_message(message_text: String):
	var json = JSON.new()
	var err = json.parse(message_text)
	if err == OK:
		var data = json.get_data()
		# Rutare mesaje către restul jocului
	else:
		print("NetworkManager: Eroare parsare JSON")

# Trimite un pachet prin Relay către un anumit jucător
func send_relay_packet(target_username: String, payload: Dictionary):
	if is_connected_to_server:
		var wrapped_msg = {
			"target": target_username,
			"payload": payload
		}
		socket.send_text(JSON.stringify(wrapped_msg))
	else:
		print("NetworkManager: Tentativă trimitere pachet în mod OFFLINE!")
