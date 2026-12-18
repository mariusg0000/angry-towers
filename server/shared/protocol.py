import json

# Define message types as constants
MSG_JOIN = "join"
MSG_JOIN_OK = "join_ok"
MSG_JOIN_ERR = "join_err"
MSG_STATE = "state"
MSG_MAP_DATA = "map_data"
MSG_PLACE_TOWER = "place_tower"
MSG_SELL_TOWER = "sell_tower"
MSG_UPGRADE_TOWER = "upgrade_tower"
MSG_READY = "ready"
MSG_WAVE_START = "wave_start"
MSG_WAVE_END = "wave_end"
MSG_STAGE_TRANSITION = "stage_transition"
MSG_STAGE_CLEAR = "stage_clear"
MSG_GAME_OVER = "game_over"
MSG_CHAT = "chat"
MSG_AIRSTRIKE = "airstrike"
MSG_ICESTRIKE = "icestrike"
MSG_ERROR = "error"

def encode_message(msg_type, **kwargs):
    """
    Creates a JSON string for a given message type and its parameters.
    """
    data = {"type": msg_type}
    data.update(kwargs)
    return json.dumps(data)

def decode_message(msg_str):
    """
    Decodes a JSON string into a dictionary.
    """
    try:
        return json.loads(msg_str)
    except json.JSONDecodeError:
        return None
