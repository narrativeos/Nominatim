#!/bin/sh
# Nominatim 停止入口（Linux / macOS）：停掉**本 checkout** 拉起的服务，别的 checkout 不受影响。
#
#   ./stop.sh          停掉本 checkout 的 serve 进程与 serve 容器
#   ./stop.sh modes    本 checkout 有没有在跑（0 有 / 1 没有 / 2 读不到状态），供 setup.sh status 用
#
# 停止不需要 venv，也不需要任何已装依赖——进程用 ps 判定，容器用 docker 的 checkout label 判定。
# 没有在跑的东西时正常退出 0。
#
# 前台 ./setup.sh 用 Ctrl+C 停就够了；这个入口是给后台启动、docker 模式、以及"忘了开在哪个终端"用的。
# 归属判定与 MinerU 同一套：进程要同时带本 checkout 的路径和 venv 内的 `nominatim serve`
# 入口，容器要带 label io.nominatim.checkout=<checkout 绝对路径>。端口猜和按名字全局扫都不安全。
set -eu

cd "$(dirname "$0")" || exit 1

ROOT="$(pwd)"
VENV="${NOMINATIM_VENV:-nominatim-venv}"
MARK="$VENV/bin/nominatim serve"
CONTAINER_LABEL="io.nominatim.checkout"
GRACE_SECONDS=10

ACTION="stop"
case "${1:-}" in
  modes) ACTION="modes" ;;
  "") ;;
  *) echo "[stop] 用法：./stop.sh [modes]" >&2; exit 1 ;;
esac

# 本 checkout 的容器：docker 不可用（未装 / daemon 没起）就当没有，不影响进程侧的判定。
CONTAINERS=""
if command -v docker >/dev/null 2>&1; then
  CONTAINERS="$(docker ps -q --filter "label=${CONTAINER_LABEL}=${ROOT}" 2>/dev/null || true)"
fi

# 读进程表；读不到时记下来而不是直接退出——容器侧可能给得出答案。
PS_ERROR=""
TABLE="$(ps -eo pid=,args= 2>/dev/null)" || PS_ERROR="ps 不可用"
# 本 checkout 拉起的 serve：路径与入口命令两个特征缺一不可。
TARGETS=""
[ -n "$PS_ERROR" ] || TARGETS="$(printf '%s\n' "$TABLE" | awk -v root="$ROOT/" -v mark="$MARK" \
  'index($0, root) && index($0, mark) { print $1 }')"

if [ "$ACTION" = "modes" ]; then
  if [ -n "$CONTAINERS" ]; then
    for id in $CONTAINERS; do
      echo "[status] serve 容器在跑：id $(printf '%s' "$id" | cut -c1-12)"
      HP="$(docker port "$id" 8088/tcp 2>/dev/null | head -n 1)"
      if [ -n "$HP" ]; then echo "[status] 服务地址：http://${HP}"; fi
    done
    exit 0
  fi
  if [ -n "$TARGETS" ]; then
    for pid in $TARGETS; do
      ARGS="$(printf '%s\n' "$TABLE" | awk -v p="$pid" '$1 == p { sub(/^[0-9]+ +/, ""); print; exit }')"
      echo "[status] serve 在跑：pid $pid"
      SERVER="$(printf '%s\n' "$ARGS" | tr ' ' '\n' | awk '/^--server$/{getline; print; exit}')"
      if [ -n "$SERVER" ]; then PORT="${SERVER##*:}"; else PORT=8088; fi
      if command -v nc >/dev/null 2>&1 && nc -z 127.0.0.1 "$PORT" 2>/dev/null; then
        echo "[status] 端口 127.0.0.1:$PORT 可连接。"
      else
        echo "[status] 端口 127.0.0.1:$PORT 暂时连不上（可能还在启动）。"
      fi
    done
    exit 0
  fi
  if [ -n "$PS_ERROR" ]; then
    echo "[stop] 无法读取进程表（${PS_ERROR}）。" >&2
    exit 2
  fi
  exit 1
fi

if [ -z "$CONTAINERS" ] && [ -z "$TARGETS" ]; then
  if [ -n "$PS_ERROR" ]; then
    echo "[stop] ${PS_ERROR}，也没查到本 checkout 的容器。" >&2
    exit 2
  fi
  echo "[stop] 本 checkout 没有在跑的服务，什么也没做。"
  exit 0
fi

# 容器先停：docker stop 自带优雅退出，--rm 的容器停了即消失，不用补 KILL。
for id in $CONTAINERS; do
  echo "[stop] docker stop $(printf '%s' "$id" | cut -c1-12)"
  docker stop "$id" >/dev/null || echo "[stop] 容器 $(printf '%s' "$id" | cut -c1-12) 停不掉，稍后用 docker ps 确认。" >&2
done

if [ -z "$TARGETS" ]; then
  echo "[stop] 已停止。"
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
  if [ -z "$STUCK" ]; then break; fi
  sleep 0.2
  i=$((i + 1))
done
for pid in $STUCK; do
  echo "[stop] KILL $pid（TERM 后 ${GRACE_SECONDS}s 未退出）"
  kill -9 "$pid" 2>/dev/null || true
done

echo "[stop] 已停止。"
