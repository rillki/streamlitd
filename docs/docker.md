# Docker

The repository's [`Dockerfile`](../Dockerfile) builds any streamlitd app into a small image that runs
as a non-root user. Copy it into your project and build. For servers without Docker, see
[Deployment](deployment.md).

## Quick start

With streamlitd from the dub registry (as in [Getting started](getting-started.md)), put the
Dockerfile next to your `dub.json` and add a `.dockerignore`:

```text
myapp/
├── dub.json
├── source/app.d
├── .streamlitd/config.toml     (optional)
├── Dockerfile                  copied from the streamlitd repository
└── .dockerignore
```

`.dockerignore` keeps build output and secrets out of the build:

```text
.dub/
myapp
**/secrets.toml
.streamlitd/users.json
.streamlitd/auth_secret
```

(`myapp` is your binary; dub names it after the project.) Then:

```sh
docker build -t myapp .
docker run -d --name myapp -p 8501:8501 myapp
```

Open <http://localhost:8501>.

## How the image is built

**Build stage.** It starts from a curated D image,
[`kirillsaidov/dlang`](https://github.com/kirillsaidov/dlang-docker): Ubuntu 24.04 with the compiler
and dub from the official `install.sh`, plus OpenSSL and zlib headers. It builds the app in release
mode and collects the app folder's run-time files.

| Build argument | Default | |
|---|---|---|
| `DLANG_IMAGE` | `kirillsaidov/dlang:ldc2-latest` | the build image; pin a version for repeatable builds (`ldc2-2.114.0`), or use DMD (`dmd-latest`) for faster builds while developing |
| `APP` | `.` | the folder of the dub project to build, relative to the build context |

```sh
docker build --build-arg DLANG_IMAGE=kirillsaidov/dlang:ldc2-2.114.0 -t myapp:1.0 .
```

The build uses the compiler the image names (`ldc2` or `dmd`).

**Runtime stage.** Plain `ubuntu:24.04` with `libssl3`, `zlib1g` and `ca-certificates`: the compilers
from `install.sh` link the D runtime statically, so the binary needs nothing else. The image is
about 140 MB, most of it Ubuntu.

`/app` holds:

- `app`: the binary (the entrypoint);
- everything else in the app folder **except** sources (`source/`, `*.d`), dub files and build
  output, the Docker files, `secrets.toml`, `users.json` and `auth_secret`. So `.streamlitd/config.toml`
  and the files it names (favicon, CSS, element scripts) and data files are there.

The app runs as the user `app`, which owns `/app`: it can create folders such as `data/` and write
`.streamlitd/users.json` and `.streamlitd/auth_secret`.

## Running

```sh
docker run -d --name myapp -p 8501:8501 \
  -v $PWD/.streamlitd/secrets.toml:/app/.streamlitd/secrets.toml:ro \
  -v myapp-state:/app/.streamlitd \
  -v myapp-data:/app/data \
  -e STREAMLITD_SERVER_BASEURLPATH=/sales \
  myapp --max-sessions 200
```

- **Secrets** are never in the image: mount `secrets.toml` read-only.
- **State.** Sign-up and the user commands write `.streamlitd/users.json`; an `[auth]` section without
  `cookie_secret` writes `.streamlitd/auth_secret`. Keep `.streamlitd` on a volume (here
  `myapp-state`), or every new container forgets the accounts and logs everybody out. A new named
  volume starts with the image's files, including `config.toml`; after that, the volume's copy wins.
- **Data** your app writes belongs on a volume too (`/app/data` above).
- **Settings** come from `config.toml`, from `STREAMLITD_*` variables (`-e`), or from arguments after
  the image name, which win ([Configuration](configuration.md)). The image doesn't set the address
  or port: the defaults are `0.0.0.0:8501`.
- **Health.** `GET /_stcore/health` returns `ok` (under the base path, if you set one). The image's
  own `HEALTHCHECK` opens a TCP connection to the port in `STREAMLITD_PORT` or
  `STREAMLITD_SERVER_PORT` (default 8501): when you change the port in `config.toml` or with
  `--port`, set the variable too.

Accounts from the [command line](authentication.md#command-line), in the running container (it asks
for the password):

```sh
docker exec -it myapp /app/app --add-user ann --roles admin
```

## docker-compose

The app behind nginx ([nginx config](deployment.md#nginx-app-under-sales)):

```yaml
services:
  dashboard:
    build: .                             # the folder with dub.json and the Dockerfile
    restart: unless-stopped
    environment:
      STREAMLITD_SERVER_BASEURLPATH: /sales
      STREAMLITD_SERVER_TRUSTPROXY: "true"
    volumes:
      - state:/app/.streamlitd
      - ./.streamlitd/secrets.toml:/app/.streamlitd/secrets.toml:ro
      - data:/app/data
    expose: ["8501"]

  nginx:
    image: nginx:1.27
    ports: ["80:80"]
    volumes: ["./nginx.conf:/etc/nginx/conf.d/default.conf:ro"]
    depends_on: [dashboard]

volumes:
  state:
  data:
```

## A local streamlitd checkout

With a path dependency (`"streamlitd": { "path": "../streamlitd" }`), the build context must contain
both folders. Build from the folder that holds them, with the repository's Dockerfile and `APP` set
to your app's folder:

```sh
cd ~/projects                        # contains streamlitd/ and myapp/
docker build -f streamlitd/Dockerfile --build-arg APP=myapp -t myapp .
```

Docker reads `.dockerignore` from the root of the build context (here `~/projects`), not from
`streamlitd/` or `myapp/`: put one there (`**/.dub/`, `**/secrets.toml`, `**/.streamlitd/users.json`,
`**/.streamlitd/auth_secret`).

The examples build the same way, from the repository root:

```sh
docker build --build-arg APP=examples/prod -t sales-dashboard .
docker run -d -p 8501:8501 \
  -v $PWD/examples/prod/.streamlitd/secrets.toml:/app/.streamlitd/secrets.toml:ro \
  sales-dashboard                      # http://localhost:8501/app (its baseUrlPath)
```

## When something goes wrong

| Symptom | Cause |
|---|---|
| The container exits at once: a file named in `config.toml` is missing | the file is outside the app folder, or `.dockerignore` excludes it; keep the files `config.toml` names inside the app folder |
| `permission denied` writing `.streamlitd/…` or `data/` | a bind mount owned by another user: give the folder to the container's `app` user (`docker exec myapp id` shows its uid), or use a named volume |
| The container shows `unhealthy` but the app works | the port was changed in `config.toml` or with `--port`; set `STREAMLITD_PORT` as well |
| Accounts are gone after `docker run` with a new container | `.streamlitd` is not on a volume |
| `exec format error` | the image was built for another CPU; build with `--platform linux/amd64` (or run on a matching host) |
| The build can't find streamlitd | with a path dependency, build from the parent folder ([above](#a-local-streamlitd-checkout)) |
