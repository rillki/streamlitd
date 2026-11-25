# streamlitd documentation

streamlitd lets you build data apps in **D** the way you build them in Python with
[Streamlit](https://streamlit.io). You write a plain function that runs from top to bottom on
every interaction. You get a single self-contained binary that serves the web UI.

## Start here

1. [Getting started](getting-started.md): install the toolchain and run your first app in 5 minutes.
2. [Tutorial](tutorial.md): build a sales dashboard step by step.
3. [Core concepts](concepts.md): reruns, widget state, session state, callbacks, forms and fragments.
4. [Example apps](examples.md): five larger apps to read and copy, and how to structure your own.

## Guides

**Building pages**

| Guide | What it covers |
|---|---|
| [Elements and widgets](elements-and-widgets.md) | text, Markdown, alerts, metrics, progress and spinners, every input widget (formats, typed options, reacting to changes) |
| [More elements](more-elements.md) | menu button, pagination, card (also as a link), stepper, loading placeholder, timeline, avatar, details, tags, tree select, date range, copy button, KPI with a trend, empty state, legend, proportion bar, feed, calendar grid |
| [Layout](layout.md) | sidebar, columns, tabs, expanders, containers, popovers, `st.empty`, forms, dialogs, status, fragments, chat |
| [Navigation and the app shell](navigation.md) | multipage apps (sidebar or top navigation, sections, breadcrumbs, roles), header bar, footer, banners, user menu, header controls, query params, page config, favicon, logo |
| [Data and tables](data-and-tables.md) | `DataFrame`, tables (column configuration, totals, colours, selection, tree rows), data editor |
| [Charts, maps and media](charts-and-media.md) | line/bar/area/scatter charts, Vega-Lite, Plotly, maps, images, audio, video, uploads, downloads built on click |
| [Icons](icons.md) | `":material/home:"` SVG icons for pages, buttons, alerts and Markdown; only the icons an app uses are built in; your own icon set |
| [Theming](theming.md) | 17 design styles (terminal, retro, win95, XP, themed ones like notebook, blueprint, cosmos, …) × 8 color schemes × light/dark, custom colors and fonts |

**Your own UI and endpoints**

| Guide | What it covers |
|---|---|
| [Custom UI elements](custom-elements.md) | which tool to use; your own widgets and elements in plain JavaScript, step by step: renderer, styles, registration, values, testing, debugging |
| [Iframe components](custom-components.md) | sandboxed HTML, iframes and Streamlit-protocol components (reuse existing Streamlit components) |
| [Extending streamlitd](extending.md) | your own color schemes and design styles, in D or `config.toml` |
| [JSON API endpoints](api-endpoints.md) | FastAPI-style REST endpoints served next to the app, sharing its login and data |

**Running in production**

| Guide | What it covers |
|---|---|
| [Configuration](configuration.md) | `config.toml`, environment variables, command-line flags, build options (Plotly, maps, API docs), `secrets.toml` |
| [Deployment](deployment.md) | release builds, systemd, reverse proxies, health checks, scaling |
| [Docker](docker.md) | the Dockerfile, volumes for secrets and accounts, docker-compose |
| [Authentication](authentication.md) | sign-up with automatic password hashing, roles, admin panel, account page, invites, login limits, CLI user commands, users in secrets.toml, OIDC single sign-on (Google, Entra ID, Keycloak…), `st.user` |
| [Custom user stores](custom-user-stores.md) | keep the accounts in your own database |
| [Security and performance](security-and-performance.md) | threads and blocking calls, data shared between users, user text in Markdown, blocking external images, a checklist for shared apps |
| [Testing](testing.md) | headless `AppTest` unit tests and Playwright end-to-end tests for your app |

**Learning from examples**

| Guide | What it covers |
|---|---|
| [Example apps](examples.md) | a helpdesk, purchase planning, a TODO app, a Gantt planner and a live monitor: what each shows, how a larger app is structured, pitfalls |
| [Porting from Python](porting-from-python.md) | a worked migration of a Python Streamlit app and common pitfalls |

## Reference

| Page | |
|---|---|
| [Cheat sheet (Python → D)](cheatsheet.md) | every Streamlit call and its streamlitd equivalent |
| [API reference](api-reference.md) | every public function with its signature (generated from the sources) |
| [Troubleshooting & FAQ](troubleshooting.md) | common problems and their fixes |
| [Architecture](architecture.md) | how it works inside: modules, protocol, frontend (for contributors) |
| [Contributing](contributing.md) | the repository's test suite, UI audit, load test, screenshots and generators |

## Examples

The [`examples/`](../examples) folder contains runnable apps, one area each, plus five larger apps.
[examples/README.md](../examples/README.md) shows every one with a screenshot and what it covers; the
larger apps are explained in [Example apps](examples.md). Apps with a login use **alice /
streamlitd-demo** (in `todo` and `accounts`, sign up with it first). Run any of them with:

```sh
cd examples/data && dub run --compiler=ldc2
```

Then open <http://localhost:8501>. The `prod` example is served under
<http://localhost:8501/app/>, because its `.streamlitd/config.toml` sets `baseUrlPath`.
