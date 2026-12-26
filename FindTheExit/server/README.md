# Find The Exit - Dedicated Multiplayer Server

## Requirements
- Godot 4.3 or compatible Godot 4.x build.
- A Linux server with a public IP address.
- UDP port 24680 open in the server firewall and hosting provider firewall.

## Run locally
From the Godot project directory:

    PORT=24680 ./server/run.sh

The server prints a readiness message after successfully binding its UDP port.

## Run on a Linux VPS
1. Install Godot 4.3 on the VPS.
2. Upload or clone this project.
3. Allow inbound UDP port 24680 in both the OS and provider firewalls.
4. Run:

    PORT=24680 ./server/run.sh

5. Keep the process running with systemd, tmux, or an equivalent service manager.

## Protocol
Clients connect using ENet to the VPS public IP and UDP port.
They then call request_create_room() or request_join_room(code).
Rooms have a maximum of four connected players.

## Important implementation status
This is the dedicated room-management and relay server foundation.
The game client still needs matching RPC methods and a client-side
connection/menu integration before room codes work in the game.
The voice relay is only a transport hook: microphone capture,
audio encoding, Android permission handling, and playback are not
implemented by this server scaffold.
Do not expose this server publicly until client integration and
network security testing are complete.
