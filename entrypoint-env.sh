#!/bin/sh
# 环境变量驱动的 devpi 入口：
#   DEVPISERVER_HOST          监听地址（默认 0.0.0.0）
#   DEVPISERVER_PORT          监听端口（默认 3141）
#   DEVPISERVER_MIRROR_URL    上游镜像源（默认 https://pypi.org/simple）
#   DEVPISERVER_ROOT_PASSWORD root 密码（必填）
#   DEVPISERVER_SERVERDIR     数据目录（镜像默认 /devpi/server）
# 流程：初始化状态 -> 后台拉起 -> 按 mirror_url 配置 -> 切前台运行。
# 每次启动都重复执行，幂等，改环境变量重启即生效。
set -e

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') [env-entrypoint] $1"; }

if [ -z "${DEVPISERVER_ROOT_PASSWORD}" ]; then
    log "ERROR DEVPISERVER_ROOT_PASSWORD 不能为空"
    exit 1
fi

SERVERDIR="${DEVPISERVER_SERVERDIR:-/devpi/server}"
PORT="${DEVPISERVER_PORT:-3141}"
HOST="${DEVPISERVER_HOST:-0.0.0.0}"
MIRROR="${DEVPISERVER_MIRROR_URL:-https://pypi.org/simple}"
# 上游请求超时（devpi-server 默认仅 5 秒，抓大索引页容易超时 502）
REQUEST_TIMEOUT="${DEVPISERVER_REQUEST_TIMEOUT:-60}"

# offline 模式：DEVPISERVER_OFFLINE=true 时上游指向本机黑洞端口，
# 物理上杜绝任何对外请求，仅服务本地已缓存的包。
case "${DEVPISERVER_OFFLINE:-false}" in
    true|TRUE|1|yes|Yes)
        MIRROR="http://127.0.0.1:9/simple"
        log "INFO offline 模式已启用：上游为本机黑洞，仅服务本地缓存"
        ;;
esac

# 1) 首次启动初始化状态目录
if [ ! -f "${SERVERDIR}/.serverversion" ]; then
    log "INFO 初始化 devpi 状态目录 ${SERVERDIR}"
    devpi-init --root-passwd "${DEVPISERVER_ROOT_PASSWORD}"
fi

# 2) 后台临时拉起 devpi-server，用于 API 配置
devpi-server --host "${HOST}" --port "${PORT}" --restrict-modify root --request-timeout "${REQUEST_TIMEOUT}" &
SERVER_PID=$!

# 3) 等服务就绪（最多 60 秒）
python3 - <<'PYEOF'
import os, sys, time, urllib.request
port = os.environ.get("DEVPISERVER_PORT", "3141")
url = "http://127.0.0.1:%s/+api" % port
for _ in range(60):
    try:
        urllib.request.urlopen(url, timeout=2)
        sys.exit(0)
    except Exception:
        time.sleep(1)
sys.exit(1)
PYEOF
log "INFO devpi-server 已就绪"

# 4) 用 devpi-client 设置 root/pypi 的上游镜像（幂等）
devpi use "http://127.0.0.1:${PORT}" >/dev/null
devpi login root --password "${DEVPISERVER_ROOT_PASSWORD}" >/dev/null
devpi index root/pypi mirror_url="${MIRROR}" >/dev/null
log "INFO mirror_url = ${MIRROR}"

# 5) 停掉后台实例，切前台正式运行
kill "${SERVER_PID}" 2>/dev/null || true
wait "${SERVER_PID}" 2>/dev/null || true
log "INFO 正式启动 devpi-server (${HOST}:${PORT})"
exec devpi-server --host "${HOST}" --port "${PORT}" --restrict-modify root --request-timeout "${REQUEST_TIMEOUT}"
