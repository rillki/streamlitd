# Deployment

A streamlitd app is **one executable**. The web UI, chart libraries, fonts and icons are
compiled into it. Deploying means copying that binary (plus your data files, `.streamlitd/config.toml`
and the files it names, such as a favicon or a design's CSS) to a server and running it behind a
reverse proxy.

## 1. Release build

```sh
dub build --compiler=ldc2 --build=release
```

LDC from Ubuntu's `ldc` package links the D runtime dynamically (`libphobos2-ldc-shared`); LDC and
DMD from `dlang.org/install.sh` (and the [Docker](docker.md) build image) link it statically. To get a
binary that only needs libc, OpenSSL and zlib with Ubuntu's LDC too, add this to your `dub.json`:

```json
"dflags-ldc": ["-link-defaultlib-shared=false"]
```

```
$ ldd ./myapp
    libssl.so.3  libcrypto.so.3  libz.so.1  libm.so.6  libgcc_s.so.1  libc.so.6
```

A release build of the `hello` example is about 12 MB. Copy the binary to any Linux machine with
the same (or newer) glibc and OpenSSL 3.

## 2. Run it as a service (systemd)

`/etc/systemd/system/sales-dashboard.service`:

```ini
[Unit]
Description=Sales dashboard (streamlitd)
After=network-online.target

[Service]
User=streamlitd
# the working directory contains .streamlitd/ and data/
WorkingDirectory=/opt/sales-dashboard
ExecStart=/opt/sales-dashboard/myapp --host 127.0.0.1 --port 8501 --quiet
Restart=on-failure
Environment=STREAMLITD_THEME_SCHEME=finance
# secrets.toml readable only by this user: chmod 600 .streamlitd/secrets.toml
NoNewPrivileges=true
ProtectSystem=strict
# the app writes its data, and with [auth] .streamlitd/users.json and .streamlitd/auth_secret
ReadWritePaths=/opt/sales-dashboard/data /opt/sales-dashboard/.streamlitd

[Install]
WantedBy=multi-user.target
```

```sh
sudo systemctl daemon-reload && sudo systemctl enable --now sales-dashboard
journalctl -u sales-dashboard -f        # logs (errors go to stderr)
```

## 3. Docker

The repository's multi-stage [`Dockerfile`](../Dockerfile) builds your app on a curated D image
([`kirillsaidov/dlang`](https://github.com/kirillsaidov/dlang-docker)) and runs it from plain Ubuntu as
a non-root user, without sources or secrets. Copy it next to your `dub.json`:

```sh
docker build -t myapp .
docker run -d -p 8501:8501 -v myapp-state:/app/.streamlitd myapp
```

[Docker](docker.md) covers the build arguments, volumes for secrets and accounts, settings,
health checks, docker-compose and building with a local streamlitd checkout.

## 4. Reverse proxy

streamlitd speaks plain HTTP plus a WebSocket at `<base>/_stcore/ws`. Terminate TLS at the
proxy, and forward the `Upgrade`, `Host` and `X-Forwarded-Proto` headers.

### nginx (app under `/sales/`)

```nginx
location /sales/ {
    proxy_pass http://127.0.0.1:8501;        # no trailing slash: keep the /sales prefix
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_read_timeout 86400;                # keep idle WebSockets open
    client_max_body_size 200m;               # match --max-upload-mb
}
```

Start the app with `--base-url-path /sales` (or `[server] baseUrlPath = "/sales"`). All URLs
the frontend uses are relative to that base, including deep links to pages.

### Traefik (labels)

```yaml
labels:
  - traefik.http.routers.sales.rule=Host(`apps.example.com`) && PathPrefix(`/sales`)
  - traefik.http.services.sales.loadbalancer.server.port=8501
```

### Origin checks behind a proxy

WebSocket and upload requests are only accepted when the browser's `Origin` matches the `Host`
header the app sees. Either forward `Host` (as above), or allow the public origin explicitly:

```toml
[server]
allowedOrigins = ["https://apps.example.com"]
```

## 5. Health checks and monitoring

- `GET <base>/_stcore/health` returns `ok` with HTTP 200. Use it for load balancer and
  Kubernetes probes. It does not require login.
- The server logs to stdout/stderr (journald or `docker logs`): the startup lines, login failures,
  and runs that held a thread for a second or more (`[server] slowRunWarningMs`).
- Errors from app code are shown to the user and are not logged. Wrap sensitive sections with
  your own logging (`std.stdio.stderr.writeln`, `vibe.core.log.logError`).
- Other public routes: `GET <base>/favicon.ico` (and `/favicon.ico` at the server root) serves the
  app's favicon; `<base>/docs` and `<base>/openapi.json` serve Swagger UI and the OpenAPI document when
  `[api] docs = true` ([API endpoints](api-endpoints.md#openapi-and-swagger-ui)).

## 6. Sizing and scaling

- **One process serves many users.** Each run executes on a worker thread
  (`--script-threads`, default one per CPU core), so CPU-heavy pages don't block each other.
  - The repository's load test runs 100 simultaneous sessions on 2 script threads: a p95 run time
    of about 20 ms, and while one session blocks its thread for 1.5 s the others still finish in
    about 25 ms. It also checks that no session sees another's values. Run it with other numbers:
    `(cd tests/load && dub build --compiler=ldc2) && node tests/load/load.mjs --sessions 200 --threads 4`.
  - Wrap blocking, non-vibe calls (ODBC, C drivers, `std.net.curl`) in `blocking(...)`, so they
    don't hold up the other sessions on the same thread
    ([Threads](security-and-performance.md#threads-and-blocking-calls)).
- **Memory:** each session keeps its widget values, `st.session` contents, uploaded files and
  the media it currently shows. Use `--max-sessions` and `--idle-timeout` to bound it. An idle tab
  that hits the timeout reconnects with a fresh session, so its state is lost.
- **Multiple replicas** behind a load balancer need **sticky sessions**: a browser tab must talk
  to the same process, because the WebSocket session, uploads and media URLs live in that process.
  Use cookie-based affinity (Traefik `sticky.cookie`, nginx `ip_hash` or `sticky`). Caches are
  per process.
- **Restarts** drop sessions. Browsers reconnect automatically (with a "Connecting…" banner) and
  start a fresh session. Keep anything important in a database, not in `st.session`.

## 7. Kubernetes (sketch)

```yaml
containers:
  - name: dashboard
    image: registry.example.com/sales-dashboard:1.0
    args: ["--base-url-path", "/sales"]
    ports: [{ containerPort: 8501 }]
    readinessProbe: { httpGet: { path: /sales/_stcore/health, port: 8501 } }
    livenessProbe:  { httpGet: { path: /sales/_stcore/health, port: 8501 } }
    volumeMounts:
      - { name: secrets, mountPath: /app/.streamlitd/secrets.toml, subPath: secrets.toml, readOnly: true }
volumes:
  - name: secrets
    secret: { secretName: sales-dashboard-secrets }
```

For more than one replica, enable session affinity, e.g. with the ingress annotation
`nginx.ingress.kubernetes.io/affinity: cookie`.

## 8. Security checklist

- [ ] Put the app behind a TLS-terminating proxy; keep it on `127.0.0.1` or a private network.
- [ ] Keep `secrets.toml` out of git and out of images; mount it read-only.
- [ ] Use `[auth]` (see [Authentication](authentication.md)) for anything non-public; set a
      long random `cookie_secret` (or keep the generated `.streamlitd/auth_secret`).
- [ ] With accounts: keep the user store (`.streamlitd/users.json`, or `users_file`) on a persistent,
      backed-up volume that only the app's user can read and write; one server process per file. Behind a
      proxy, set `[server] trustProxy = true` so login limits see the real client address.
- [ ] Set `allowedOrigins` only if you really embed the app on another site.
- [ ] Set `--max-upload-mb`, `--max-sessions` and `--idle-timeout` to fit your environment.
- [ ] Keep the API docs (`[api] docs`, off by default) off on public deployments unless you want the
      API's description to be visible; without the dub version `StreamlitdApiDocs` they are not in
      the binary at all ([API endpoints](api-endpoints.md#openapi-and-swagger-ui)).
- [ ] Only use custom components you trust (they run with access to the page).
