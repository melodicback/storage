#!/bin/bash
# deploy.sh — собрать и перезапустить панель + build-api на VPS.
# Запускать из корня quant-panel (там, куда склонирован репозиторий).
#
# Требует: go, python3 (node — только если frontend пересобираешь, необязательно).
# Логи: ./logs/panel.log, ./logs/api.log
#
#   ./deploy.sh          — собрать оба Go-бинаря, развернуть compiler, перезапустить
#   ./deploy.sh frontend — то же + npm ci && npm run build (нужен node)

set -euo pipefail
cd "$(dirname "$0")"

BUILD_FRONTEND=0
[ "${1:-}" = "frontend" ] && BUILD_FRONTEND=1

echo "== [1/4] build backend =="
( cd server/backend && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o backend . )

echo "== [2/4] build build-api =="
( cd api-server && CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o build-api . )

echo "== [3/4] compiler next to build-api =="
tar -cJf api-server/compiler.tar.xz \
    --exclude='compiler/common/server_config.h' \
    --exclude='__pycache__' \
    --exclude='compiler/bin' \
    compiler/
rm -rf api-server/compiler
tar -xJf api-server/compiler.tar.xz -C api-server/

if [ "$BUILD_FRONTEND" = "1" ]; then
    echo "== frontend build =="
    ( cd server/frontend && npm ci && npm run build )
fi

echo "== [4/4] restart =="
pkill -x backend  2>/dev/null || true
pkill -x build-api 2>/dev/null || true
sleep 1

mkdir -p logs

# панель (backend находит ../frontend/dist относительно cwd)
( cd server/backend && nohup ./backend > ../../logs/panel.log 2>&1 & )

# build-api (находит ./compiler рядом с бинарником)
( cd api-server && nohup ./build-api > ../logs/api.log 2>&1 & )

sleep 1
echo ""
echo "== ГОТОВО =="
echo "  панель:     http://<VPS_IP>:8080"
echo "  build-api:  http://<VPS_IP>:9090"
echo "  логи:       logs/panel.log, logs/api.log"
echo "  токен панели:  server/backend/config.json (поле token)"
