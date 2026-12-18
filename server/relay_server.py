"""
Filename: godot/server/relay_server.py
Purpose: Master Server with integrated Relay/Tunneling logic.
         Handles Auth, Lobby, and routes game packets between Host and Clients.
"""

from fastapi import FastAPI, WebSocket, WebSocketDisconnect, Depends, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import Session
import json
import uuid

from database import init_db, get_db, User
from auth import get_password_hash, verify_password, create_access_token

# Initialize DB
init_db()

app = FastAPI(title="Angry Towers Relay Master")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# --- Memory State ---
# active_sessions = { "session_id": { "host": websocket, "clients": [ws1, ws2], "name": "Room Name" } }
active_sessions = {}
# connected_users = { "username": websocket }
connected_users = {}

# --- Relay Logic ---

@app.websocket("/ws/relay/{username}")
async def relay_endpoint(websocket: WebSocket, username: str):
    await websocket.accept()
    connected_users[username] = websocket
    print(f"User {username} connected to Relay.")
    
    try:
        while True:
            data = await websocket.receive_text()
            msg = json.loads(data)
            
            # Message Format: { "target": "username", "payload": { ... } }
            target = msg.get("target")
            payload = msg.get("payload")
            
            if target and target in connected_users:
                # Tunnel the packet to the destination
                await connected_users[target].send_text(json.dumps({
                    "from": username,
                    "payload": payload
                }))
            elif target == "all_in_session":
                # Implementation for broadcast within a room could go here
                pass
                
    except WebSocketDisconnect:
        if username in connected_users:
            del connected_users[username]
        print(f"User {username} disconnected.")

# --- Standard Auth & Lobby Endpoints (Simplified Port) ---

@app.post("/register")
def register(user_data: dict, db: Session = Depends(get_db)):
    username = user_data.get("username")
    password = user_data.get("password")
    if db.query(User).filter(User.username == username).first():
        raise HTTPException(status_code=400, detail="User exists")
    new_user = User(username=username, password_hash=get_password_hash(password))
    db.add(new_user)
    db.commit()
    return {"status": "ok"}

@app.post("/login")
def login(user_data: dict, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.username == user_data.get("username")).first()
    if not user or not verify_password(user_data.get("password"), user.password_hash):
        raise HTTPException(status_code=401, detail="Invalid credentials")
    
    token = create_access_token(data={"sub": user.username})
    return {"access_token": token, "token_type": "bearer", "username": user.username}

@app.get("/sessions")
def list_sessions():
    # Returns a list of active host rooms for the Server Browser
    return [{"id": k, "name": v["name"], "host": v["host_name"]} for k, v in active_sessions.items()]

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
