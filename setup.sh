#!/bin/sh
# Nominatim 本地一键启动（Linux / macOS）：首次运行建环境并装依赖，之后只启动服务。
#
#   ./setup.sh                 # 默认 serve：在 nominatim-project 上起内置 Web 服务
#   ./setup.sh serve [--server host:port ...]   # 透传参数给 `nominatim serve`
#   ./setup.sh status|install|stop|restart
#
# 更新代码或依赖用 ./update.sh（拉取 → 重装 → 自动重启本 checkout 的服务）。
#   ./setup.sh --help
#
# 数据库不在这里管：PostGIS 容器按 utils/setup-docker-db.sh 的说明自行准备，
# 连接串放在 nominatim-project/.env（见 README 第 3 步）。
# 可用环境变量：
#   NOMINATIM_VENV=…          虚拟环境目录（默认 nominatim-venv）
#   NOMINATIM_PROJECT_DIR=…   项目目录（默认 nominatim-project，serve 从这里读 .env）
set -eu

cd "$(dirname "$0")" || exit 1

VENV="${NOMINATIM_VENV:-nominatim-venv}"
PROJECT_DIR="${NOMINATIM_PROJECT_DIR:-nominatim-project}"

log() { echo "[setup] $*"; }
die() { echo "[setup] $*" >&2; exit 1; }

ACTION="serve"
case "${1:-}" in
  serve | install | restart)
    ACTION="$1"
    shift
    ;;
  status | stop)
    ACTION="$1"
    shift
    ;;
  --help | -h)
    awk 'NR == 1 { next } /^set -eu/ { exit } { sub(/^# ?/, ""); print }' "$0"
    exit 0
    ;;
  "") ;;
  *)
    # 其余参数视为 serve 的透传参数（如 --server 0.0.0.0:8088）。
    ;;
esac

# 停与查是只读请求，不应创建环境或触发安装。进程归属用 ps 判定，连 Python 都不需要。
if [ "$ACTION" = "stop" ]; then
  exec ./stop.sh
fi
if [ "$ACTION" = "status" ]; then
  set +e
  ./stop.sh modes
  RC=$?
  set -e
  case "$RC" in
    0) ;;
    1) log "本 checkout 的 serve 没有在跑。" ;;
    *) exit "$RC" ;;
  esac
  exit 0
fi

if [ ! -x "$VENV/bin/nominatim" ]; then
  if [ ! -x "$VENV/bin/python" ]; then
    if command -v uv >/dev/null 2>&1; then
      log "用 uv 创建虚拟环境 $VENV"
      uv venv "$VENV"
    else
      PY=""
      for candidate in python3.12 python3.11 python3.13 python3 python; do
        if command -v "$candidate" >/dev/null 2>&1 &&
          "$candidate" -c 'import sys, venv, ensurepip; sys.exit(0 if sys.version_info >= (3, 9) else 1)' 2>/dev/null; then
          PY="$candidate"
          break
        fi
      done
      [ -n "$PY" ] || die "需要 Python 3.9+（带 venv/pip）。装好后再运行，或安装 uv 后重试。"
      log "用 $PY 创建虚拟环境 $VENV"
      "$PY" -m venv "$VENV" || die "创建虚拟环境失败（Debian/Ubuntu 需 apt install python3-venv）"
    fi
  fi
  PYTHON="$VENV/bin/python"
  # Nominatim 的包不是 editable 安装（README 的方式），入口命令在不在就是依赖是否就绪的标志。
  # PyICU 在 macOS 上需要 ICU 在 PATH/PKG_CONFIG_PATH 里，见 README 第 2 步。
  log "安装 nominatim-api / nominatim-db 与 serve 依赖（首次运行需要几分钟）"
  if command -v uv >/dev/null 2>&1; then
    uv pip install -p "$PYTHON" ./packaging/nominatim-api ./packaging/nominatim-db falcon starlette uvicorn ||
      die "依赖安装失败，可手动执行：uv pip install -p $PYTHON ./packaging/nominatim-api ./packaging/nominatim-db falcon starlette uvicorn"
  else
    "$PYTHON" -m pip install --upgrade pip >/dev/null || true
    "$PYTHON" -m pip install ./packaging/nominatim-api ./packaging/nominatim-db falcon starlette uvicorn ||
      die "依赖安装失败，可手动执行：$PYTHON -m pip install ./packaging/nominatim-api ./packaging/nominatim-db falcon starlette uvicorn"
  fi
  log "依赖安装完成"
fi

PYTHON="$VENV/bin/python"

# restart 先停旧服务再重装：旧进程还在跑时替换 site-packages，会让 import 落在半新半旧的树上。
if [ "$ACTION" = "restart" ]; then
  ./stop.sh || die "旧服务没停干净；先 ./stop.sh 看情况，再手动 ./setup.sh。"
fi

# install / restart 要重装两个包：非 editable 安装下，site-packages 里还是旧代码，
# 新代码不重装就不生效。--no-deps 只动这两个包，不折腾 PyICU 这类重依赖。
if [ "$ACTION" = "install" ] || [ "$ACTION" = "restart" ]; then
  if [ "$ACTION" = "install" ]; then
    set +e
    ./stop.sh modes >/dev/null
    RC=$?
    set -e
    [ "$RC" = "0" ] && log "注意：本 checkout 的 serve 还在跑；新代码要 ./stop.sh 后重启才生效。"
  fi
  log "重装 nominatim-api / nominatim-db（让当前代码进入 ${VENV}）"
  if command -v uv >/dev/null 2>&1; then
    uv pip install -p "$PYTHON" --reinstall-package nominatim-api --reinstall-package nominatim-db \
      ./packaging/nominatim-api ./packaging/nominatim-db ||
      die "重装失败，可手动执行：uv pip install -p $PYTHON --reinstall-package nominatim-api --reinstall-package nominatim-db ./packaging/nominatim-api ./packaging/nominatim-db"
  else
    "$PYTHON" -m pip install --force-reinstall --no-deps ./packaging/nominatim-api ./packaging/nominatim-db ||
      die "重装失败，可手动执行：$PYTHON -m pip install --force-reinstall --no-deps ./packaging/nominatim-api ./packaging/nominatim-db"
  fi
fi

if [ "$ACTION" = "install" ]; then
  log "环境就绪：$("$VENV/bin/nominatim" --version 2>/dev/null || echo "$VENV")"
  exit 0
fi

[ -d "$PROJECT_DIR" ] || die "项目目录 $PROJECT_DIR 不存在；按 README 第 4 步先建好并导入数据，或设 NOMINATIM_PROJECT_DIR。"

if [ "$ACTION" != "restart" ]; then
  # 本 checkout 已有 serve 在跑就提醒一句，不拦启动（归属判定只有一份实现，在 stop.sh）。
  set +e
  ./stop.sh modes >/dev/null
  RC=$?
  set -e
  if [ "$RC" = "0" ]; then
    log "注意：本 checkout 已有 serve 在跑；再启动会重复占用端口。需要换代码时先 ./stop.sh。"
  fi
fi

# 前台运行，Ctrl+C 即停；后台起的用 ./stop.sh 停。serve 的项目目录默认是 cwd，显式传入。
log "启动 serve：http://127.0.0.1:8088（项目目录 ${PROJECT_DIR}）"
exec "$VENV/bin/nominatim" serve --project-dir "$PROJECT_DIR" "$@"
