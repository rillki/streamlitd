# Security and performance

What to watch for when many people use an app: threads and calls that block them, data shared
between users, text that users typed, images from other sites, and the checks that belong on the
server. The [example apps](examples.md#pitfalls) list the problems they ran into in practice.

## Threads and blocking calls

By default each run executes on a vibe.d **worker thread** (`--script-threads`, default: one
per CPU core). A CPU-heavy run therefore does not block other users. Worker threads have a vibe.d
event loop, so vibe.d drivers (PostgreSQL, MongoDB, HTTP client) work inside `app`.

Several sessions share one worker thread (each run is a vibe.d task, a fiber). A run that waits in
a vibe.d call (database query, HTTP request, `st.sleep`) lets the others continue. A run that
**blocks the thread** stops the other sessions on that thread until it returns. Examples are a
non-vibe driver (ODBC, a C library), `std.net.curl`, `Thread.sleep`, or a long loop.

**`blocking`** runs such a call on a thread of its own while the session waits, so the others go
on:

<!-- wrap -->
```d
import core.thread : Thread;
import core.time : msecs;
auto rows = blocking(() {                 // e.g. an ODBC query
    Thread.sleep(200.msecs);
    return ["a", "b"];
});
st.write("Rows:", rows.length);
```

**Finding them.** A watchdog on each thread notices when something held it for a second or more
(`[server] slowRunWarningMs`, 0 = off) and logs the page that ran there last:

```
streamlitd: a thread was held for 1.8 s, last run on it: page /reports; calls that block (...) stall other sessions on it: wrap them in blocking(...)
```

The load test (`tests/load/load.mjs --sessions 100 --threads 2`, as `run-tests.sh` runs it) checks this: with 100 sessions on 2 threads, while one session
blocks for 1.5 s, the 99 others finish their runs in about 25 ms.

**What is shared between users:**

| Per session (browser tab) | Shared by everybody |
|---|---|
| widget values, `st.session`, the current page, `st.user`, `st.context` | `cacheData`/`cacheResource` caches, module-level `shared`/`__gshared` variables, files and databases |

- **Module-level variables are thread-local in D.** `int visits;` at module level is a separate
  variable in every worker thread, so different users would see different values. For data
  shared between users:
  - declare it `shared` (with `core.atomic`) or `__gshared`, and protect it with a `Mutex`;
  - or use `cacheResource` / `cacheData`, which are thread-safe.
- **Caches compute once.** When several sessions ask a `cacheData`/`cacheResource` for the same
  missing value at the same time, one computes it and the others wait for the result: one
  connection pool, one slow query. If the computation throws, the next caller tries again.
- Use `st.sleep(seconds)` instead of `Thread.sleep`. It yields, and it lets a newer event
  interrupt the run.
- `--script-threads 0` runs every script on the event-loop thread as fibers, which is simpler
  to debug. Then one CPU-bound session does delay the others.

## User text in Markdown

`st.markdown`, `st.write`, labels, captions, toasts, feeds, timelines and dialog titles read
**Markdown**. Text that users typed is Markdown too, unless you escape it. `![x](http://…)` in a
ticket title then becomes an image that every other viewer's browser loads: a tracking pixel that
tells a stranger who looked, and when. Links and `:red[…]` "official" text can be faked the same
way. Raw HTML and `javascript:` links are always neutralised, but Markdown itself is not.
It matters when one person's text is shown to others (tickets, comments, names in a shared app).
Echoing people's own input back to them, as the `hello` example does, harms no one.
`escapeMarkdown` shows such text exactly as it was typed:

<!-- wrap -->
```d
auto title = st.textInput("Title");
st.subheader("Ticket: " ~ escapeMarkdown(title));        // shown as typed, never formatted
st.markdown("**" ~ escapeMarkdown(title) ~ "** was saved"); // your formatting, their text
```

Tables (`st.dataframe`, `st.table`), inputs and the navigation show text as text already.

As a safety net, `[server] externalImages = false` stops the page from loading images from other
sites at all ([below](#blocking-images-from-other-sites)).

## Blocking images from other sites

`externalImages = false` sends a Content-Security-Policy with the page that lets it load images
only from the app itself, from `data:`/`blob:` URLs, from the map tile server (`[map] tileUrl`) and
from the origins in `imageSources`. A Markdown image in text someone typed
(`![x](https://tracker.example/p.png)`) then never loads, even where an app forgot
`escapeMarkdown` ([above](#user-text-in-markdown)). Only images are
restricted: scripts and styles are not. HTML components (`st.components.html`) run
inside the page's policy, so their images follow the same rule; `st.iframe` pages from other sites
have their own.

Images your app shows by URL from another site (`st.image("https://cdn.example.com/a.png")`,
profile pictures from a single sign-on provider) need their origin in `imageSources`.

## Checklist for shared apps

- **Check every value on the server.** A client can send any widget value and any JSON to an API,
  whatever the UI allows. Check ranges, lengths and formats in the code that saves.
  (`dataEditor(maxRows:)` is enforced on the server too: extra rows are ignored.)
- **Validate records before saving.** One bad record shown on a shared page breaks it for
  everybody. `st.calendarGrid` cuts absurd ranges and skips items it can't draw, with a note; your
  own pages should be as careful.
- **Cap what grows.** Logs, alerts and per-user lists that only grow eventually slow every page.
- **Exports opened in Excel** run cells that start with `=`, `+`, `-` or `@` as formulas:
  `csvText(df, ',', true)` escapes them. The tables' own CSV download does this by itself.
- **Match records by id, not by name,** e.g. carry a hidden `id` column through `st.dataEditor`.
- **Limit sign-ups.** Open sign-up invites scripts: `[auth] signups_per_hour` (10 per address by
  default) limits them ([Authentication](authentication.md)).
- **Escape user text** that goes into Markdown ([above](#user-text-in-markdown)), and set
  `externalImages = false` as a safety net.
- **Keep secrets out of public files.** `static/` files, design CSS and element scripts are served
  without a login; secrets belong in `secrets.toml` ([Configuration](configuration.md#secrets-secretstoml)).
- **Use a database** when many users write at once: rewriting one JSON file per change is fine for
  a demo or a team.
- **Wrap blocking calls** in `blocking(...)` ([above](#threads-and-blocking-calls)).
