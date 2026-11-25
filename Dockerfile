# Build and run a streamlitd app in a container (docs/docker.md).
#
# Your own app (streamlitd from the dub registry): put this file next to your dub.json, then
#   docker build -t myapp .
#   docker run -p 8501:8501 myapp
# In the streamlitd repository (or with a path dependency), build from the folder that holds both and
# name the app folder:
#   docker build --build-arg APP=examples/prod -t sales-dashboard .
#
# The build stage uses a curated D image (https://github.com/kirillsaidov/dlang-docker): Ubuntu 24.04
# with LDC (or DMD: the ...:dmd-* tags) and dub from install.sh. Pin a tag for repeatable builds, e.g.
#   docker build --build-arg DLANG_IMAGE=kirillsaidov/dlang:ldc2-2.114.0 ...
ARG DLANG_IMAGE=kirillsaidov/dlang:ldc2-latest

FROM ${DLANG_IMAGE} AS build
WORKDIR /src
COPY . .
ARG APP=.
# /app-bin: the executable; /app-data: the app folder's run-time files (config.toml and the files it
# names, such as a favicon, CSS or element scripts; data files), without sources, build output and
# secrets
RUN DC="${D_COMPILER:-ldc2}" && cd "$APP" && dub build --compiler="$DC" --build=release \
    && bin="$(dub describe --compiler="$DC" --data=target-path --data-list | head -1)$(dub describe --compiler="$DC" --data=target-name --data-list | head -1)" \
    && cp "$bin" /app-bin \
    && mkdir -p /app-data \
    && tar -cf - --exclude=./source --exclude=./.dub --exclude='*.d' --exclude=./dub.json --exclude=./dub.sdl \
        --exclude=./dub.selections.json --exclude="./$(basename "$bin")" --exclude='secrets.toml' \
        --exclude='users.json' --exclude='auth_secret' --exclude=./Dockerfile --exclude=./.dockerignore \
        --exclude=./.git --exclude=./.gitignore . | tar -C /app-data -xf - \
    && mkdir -p /app-data/.streamlitd \
    && chmod -R u=rwX,go=rX /app-data

FROM ubuntu:24.04
# the binary links Phobos statically (LDC from install.sh does by default): it only needs OpenSSL and zlib
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        libssl3 zlib1g ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --home /app app
WORKDIR /app
# /app itself belongs to the app user too, so the app can create folders such as data/
RUN chown app:app /app
COPY --from=build /app-bin /app/app
# The app's files belong to the app user: sign-up and the CLI user commands write .streamlitd/users.json,
# an [auth] section without cookie_secret writes .streamlitd/auth_secret. Keep them on a volume:
#   docker run -v myapp-state:/app/.streamlitd ...
# Secrets are never baked into the image; mount them at run time:
#   docker run -v $PWD/.streamlitd/secrets.toml:/app/.streamlitd/secrets.toml:ro ...
COPY --from=build --chown=app:app /app-data/ /app/
USER app
EXPOSE 8501
# Address and port come from config.toml / STREAMLITD_* (defaults 0.0.0.0:8501), so `-e` overrides work.
# The health check follows the port in the environment (STREAMLITD_PORT, as the app, before STREAMLITD_SERVER_PORT).
HEALTHCHECK --interval=30s --timeout=3s CMD [ "bash", "-c", "exec 3<>/dev/tcp/127.0.0.1/${STREAMLITD_PORT:-${STREAMLITD_SERVER_PORT:-8501}}" ]
ENTRYPOINT ["/app/app"]
