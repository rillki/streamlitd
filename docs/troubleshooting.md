# Troubleshooting & FAQ

### `dub build` fails with errors inside vibe.d, or about named arguments
dub picked the wrong compiler (often `gdc`). Use `dub build --compiler=ldc2` (or `--compiler=dmd`),
or `export DC=ldc2`. LDC ≥ 1.36 or DMD ≥ 2.106 is required; gdc is not supported.

### "named arguments with Implicit Function Template Instantiation are not supported yet"
You passed a named argument to a template function, e.g. `st.radioOf("x", [1, 2], horizontal: true)`.
Give the type explicitly: `st.radioOf!int(...)`, or use the `string[]` version (`st.radio`).

### The page stays on "Running…"
Your code is in a long loop without any `st.*` call. In threaded mode (the default) other users
are not affected. Add `st.sleep(0)` (or any `st.*` call) inside long loops so the run can be
interrupted, or move the work into `cacheData`.

### "with symbol `St.xxx` is shadowing local symbol"
Inside `with (container) { ... }`, `St` method names such as `status`, `text`, `map`, `table`
and `image` win over your own variables and functions. Rename the variable, or don't use `with`
for that block.

### `st.fragment(...)` / `st.dialog(...)` with a named function
They take a delegate. Pass a lambda, `(St f) { ... }`, or wrap the function:
`import std.functional : toDelegate; st.fragment(toDelegate(&myFragment));`.

### `DuplicateWidgetID` error
Two widgets with the same type, label and parameters were created in one run (in the same form).
Give them distinct `key:` values.

### A widget resets to its default
Its label or options changed (a new widget identity), or it was not drawn in a run (for example it
was inside an `if`). Use a `key:` to keep the identity stable, and store long-lived values in
`st.session`.

### My callback's changes appear one run late
Callbacks run **before** the next run, so reading `st.session` after the widget call already sees
the change. If you change state *after* a widget was drawn (e.g. `if (st.button("Reset")) st.session["x"] = 0;`
below the widget bound to `"x"`), call `st.rerun()` to redraw.

### WebSocket fails with 403 behind a proxy
The browser's `Origin` does not match the `Host` the app sees. Forward the `Host` header
(`proxy_set_header Host $host;`), or set `[server] allowedOrigins = ["https://your.public.host"]`.

### The app works on `/` but not under `/myapp/` behind nginx
Start it with `--base-url-path /myapp`, and make sure `proxy_pass` has no trailing slash, so the
prefix is forwarded. See [Deployment](deployment.md#4-reverse-proxy).

### Maps are grey
The browser cannot reach the tile server (OpenStreetMap by default). Configure an internal tile
server: `[map] tileUrl = "https://tiles.internal/{z}/{x}/{y}.png"`.

### The container stops at startup: "favicon file not found" (or a CSS / script file)
`config.toml` names a file (`[server] favicon`, a design's `css`, an element's `js`) that isn't in
the image. The repository's [`Dockerfile`](../Dockerfile) copies the app folder's files, so keep them
inside the app folder and out of `.dockerignore`; with your own Dockerfile, copy them too. Paths are
relative to the working directory (`/app`). More in [Docker](docker.md#when-something-goes-wrong).

### "Permission denied" for `.streamlitd/auth_secret` or `users.json`
With an `[auth]` section the app writes `.streamlitd/auth_secret` (unless `cookie_secret` is set) and,
with sign-up, `.streamlitd/users.json`. The user the app runs as must be able to write there: under
systemd add the folder to `ReadWritePaths`, in Docker keep it on a volume owned by the app user
([Docker](docker.md)).

### An environment variable "doesn't work"
On/off settings take `true`/`false`, `1`/`0`, `yes`/`no` or `on`/`off`; anything else stops the app
with an error. Command-line flags win over environment variables, which win over `config.toml`
([Configuration](configuration.md)). Lists (`allowedOrigins`, `imageSources`) have no environment variable;
set them in `config.toml` (or `allowedOrigins` with `--allowed-origin`, which can be repeated).

### A custom element shows a red box
See [Custom UI elements: when something goes wrong](custom-elements.md#when-something-goes-wrong).

### Uploads fail for large files
Raise `--max-upload-mb` (default 200), and the proxy's limit (`client_max_body_size` in nginx).

### I added a file to `assets/` (library development) and it returns 404
Assets are embedded at compile time, from the list in `source/streamlitd/assetlist.d`.
Regenerate it with `python3 tools/gen_assets.py` and rebuild.

### Can I use `Thread.sleep`, threads, or global variables in my app?
- **Sleeping:** use `st.sleep` instead of `Thread.sleep`.
- **Blocking calls:** wrap calls that block the thread (non-vibe database drivers, `std.net.curl`,
  long loops) in `blocking(() => ...)`, so other users on the same worker thread are not held up.
- **Globals:** scripts run on worker threads, and plain module-level variables are
  **thread-local** in D, so each thread has its own copy. Data meant for everybody needs
  `shared`/`__gshared` and a mutex, or `cacheData`/`cacheResource`, which are thread-safe.
- `--script-threads 0` runs everything on one thread.

### Two users see each other's data, or a value differs between users
Per-user data belongs in `st.session` (one per browser tab) or in a database keyed by `st.user`.
A module-level variable is either thread-local (it differs between worker threads, so it looks
random) or `shared` (everybody sees it). See [Threads and blocking](security-and-performance.md#threads-and-blocking-calls).

### How do I connect to a database?
Create the connection or pool once with `cacheResource`, and query inside `app`. vibe.d drivers
(`vibe-d-postgresql`, `vibe-mongodriver`) work in scripts, because worker threads have an event
loop. Convert the results with `DataFrame.fromStructs` or `DataFrame.fromJson`.

### Where do errors go?
Errors in app code are shown in the page, with the stack trace. Server errors (bad config, failed
startup) are printed to stderr.

### Does it work offline / air-gapped?
Yes. All JavaScript, CSS and fonts are inside the binary. Only `st.map` tiles (configurable),
external image URLs and OIDC providers need network access.
