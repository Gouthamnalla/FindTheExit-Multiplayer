# Find The Exit Multiplayer Server

## Requirements
- Docker Engine
- Docker Compose
- A server with a public IP address
- UDP port 24680 allowed through the firewall

## Start
docker compose up -d --build

## View logs
docker compose logs -f

## Stop
docker compose down

## Network
- Protocol: UDP
- Default port: 24680
- Maximum room size: 4 players

## Client configuration
Enter the public server IP address or domain in the game's server address field.
Do not use 127.0.0.1 on a remote phone.
