#!/bin/sh
# Nominatim 停止入口（Linux / macOS）：停掉**本 checkout** 拉起的 serve 进程，别的 checkout 不受影响。
#
#   ./stop.sh          停掉本 checkout 的 nominatim serve 进程
#   ./stop.sh modes    本 checkout 有没有在跑（0 有 / 1 没有 / 2 读不到进程表），供 setup.sh status 用
#
# 停止不需要 venv，也不需要任何已装依赖——只用 ps/kill。没有在跑的东西时正常退出 0。
#
# 前台 ./setup.sh 用 Ctrl+C 停就够了；这个入口是给后台启动、以及"忘了开在哪个终端"用的。
# 进程归属判定与 MinerU 同一套：命令行里既有本 checkout 的路径、又有 venv 内的
# `nominatim serve` 入口，两个条件合起来才认，端口猜和按进程名全局扫都不安全。
set -eu

cd "$(dirname "$0")" || exit 1

ROOT="$(pwd)"
VENV="${NOMINATIM_VENV:-nominatim-venv}"
MARK="$VENV/bin/nominatim serve"
GRACE_SECONDS=10

ACTION="stop"
case "${1:-}" in
  modes) ACTION="modes" ;;
  "") ;;
  *) echo "[stop] 用法：./stop.sh [modes]" >&2; exit 1 ;;
esac

# 读进程表；读不到时报错退出，而不是默默当作"没在跑"。
TABLE="$(ps -eo pid=,args= 2>/dev/null)" || {
  echo "[stop] 无法读取进程表（ps 不可用）。" >&2
  exit 2
}
# 本 checkout 拉起的 serve：路径与入口命令两个特征缺一不可。
TARGETS="$(printf '%s\n' "$TABLE" | awk -v root="$ROOT/" -v mark="$MARK" \
  'index($0, root) && index($0, mark) { print $1 }')"

if [ "$ACTION" = "modes" ]; then
  [ -n "$TABLE" ] || { echo "[stop] 无法读取进程表。" >&2; exit 2; }
  if [ -z "$TARGETS" ]; then
    exit 1
  fi
  PORT=8088
  for pid in $TARGETS; do
    ARGS="$(printf '%s\n' "$TABLE" | awk -v p="$pid" '$1 == p { sub(/^[0-9]+ +/, ""); print; exit }')"
    echo "[status] serve 在跑：pid $pid"
    SERVER="$(printf '%s\n' "$ARGS" | tr ' ' '\n' | awk '/^--server$/{getline; print; exit}')"
    [ -n "$SERVER" ] && PORT="${SERVER##*:}"
  done
  if command -v nc >/dev/null 2>&1 && nc -z 127.0.0.1 "$PORT" 2>/dev/null; then
    echo "[status] 端口 127.0.0.1:$PORT 可连接。"
  else
    echo "[status] 端口 127.0.0.1:$PORT 暂时连不上（可能还在启动）。"
  fi
  exit 0
fi

if [ -z "$TARGETS" ]; then
  echo "[stop] 本 checkout 没有在跑的服务，什么也没做。"
  exit 0
fi

for pid in $TARGETS; do
  echo "[stop] TERM $pid"
  kill "$pid" 2>/dev/null || true
done

# 先 TERM 后 KILL：确认还活着才补 KILL，不看就发会把已退出的也算成"没响应"。
DEADLINE=$((GRACE_SECONDS * 5))
i=0
while [ "$i" -lt "$DEADLINE" ]; do
  STUCK=""
  for pid in $TARGETS; do
    kill -0 "$pid" 2>/dev/null && STUCK="$STUCK $pid"
  done
  [ -n "$STUCK" ] || STUCK=""
  [ -z "$STUCK" ] && break
  sleep 0.2
  i=$((i + 1))
done
for pid in $STUCK; do
  echo "[stop] KILL $pid（TERM 后 ${GRACE_SECONDS}s 未退出）"
  kill -9 "$pid" 2>/dev/null || true
done

echo "[stop] 已停止。"
