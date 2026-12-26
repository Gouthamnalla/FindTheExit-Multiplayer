FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates wget unzip libstdc++6 libgcc-s1 \
    libfontconfig1 libx11-6 libxext6 libxrender1 \
    libxcursor1 libxinerama1 libxrandr2 libxi6 \
    libxkbcommon0 libwayland-client0 libwayland-cursor0 \
    libwayland-egl1 libasound2 libpulse0 libudev1 \
    libgl1 libegl1 \
    && rm -rf /var/lib/apt/lists/*

RUN wget -q \
    https://github.com/godotengine/godot/releases/download/4.3-stable/Godot_v4.3-stable_linux.x86_64.zip \
    -O /tmp/godot.zip \
    && unzip -q /tmp/godot.zip -d /tmp \
    && install -m 0755 /tmp/Godot_v4.3-stable_linux.x86_64 /usr/local/bin/godot \
    && rm -f /tmp/godot.zip /tmp/Godot_v4.3-stable_linux.x86_64

WORKDIR /app
COPY server/ /app/server/

RUN printf 'config_version=5\n\n[application]\nrun/main_scene="res://server/multiplayer_server.tscn"\n' > /app/project.godot

EXPOSE 24680/udp

CMD ["godot", "--headless", "--path", "/app", "--scene", "res://server/multiplayer_server.tscn"]
