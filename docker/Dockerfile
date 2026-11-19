# Nominatim serve 镜像：从本 checkout 源码装 nominatim-{api,db}，跑内置 Web 服务。
# 构建上下文是仓库根目录（见 .dockerignore 裁剪）；项目目录不打进镜像，运行时挂载 /project。
FROM python:3.12-slim

# PyICU 在镜像里现编译，需要 ICU 开发包与编译器。
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential libicu-dev pkg-config \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . /app

# packaging/*/ 下指向仓库根的相对符号链接（src、settings、lib-sql…）在构建上下文里不保证保留，
# hatchling 的 glob 也不跟随符号链接目录；这里统一摊平成真实目录，wheel 才装得全。
RUN for dir in packaging/nominatim-api packaging/nominatim-db; do \
      for link in src settings lib-sql lib-lua data; do \
        if [ -L "$dir/$link" ]; then \
          target="$(readlink -f "$dir/$link")"; \
          rm "$dir/$link"; \
          cp -a "$target" "$dir/$link"; \
        fi; \
      done; \
    done

# psycopg[binary] 自带 libpq：slim 基础镜像没有，纯 Python 的 psycopg 会 ImportError。
RUN pip install --no-cache-dir ./packaging/nominatim-api ./packaging/nominatim-db 'psycopg[binary]' falcon starlette uvicorn

EXPOSE 8088
CMD ["nominatim", "serve", "--project-dir", "/project", "--server", "0.0.0.0:8088"]
