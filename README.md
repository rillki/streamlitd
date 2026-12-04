# streamlitd

**Streamlit for D.** Write data apps as a plain D function that reruns from top to bottom on every
interaction, the way you write them in Python with [Streamlit](https://streamlit.io).
`dub build` produces **one self-contained binary**: the web UI, charts, maps, math rendering and
fonts are compiled in, so it runs offline and deploys by copying a file.

```d
import streamlitd;

void app(St st)
{
    st.title("Hello");
    auto name = st.textInput("Your name", "World");
    auto n = st.slider("Times", 1, 10, 3);
    if (st.button("Greet", type: "primary"))
        st.success("Hello " ~ name ~ "!");
}

mixin StreamlitMain!app;
```

```sh
dub init -n myapp && cd myapp && dub add streamlitd    # streamlitd from the dub registry
# put the code above in source/app.d, then
dub run --compiler=ldc2                                # → http://localhost:8501
```

📚 **Documentation:** [docs/](docs/README.md) has the [getting started](docs/getting-started.md) guide, the
[tutorial](docs/tutorial.md), five [larger example apps](docs/examples.md) and the [Python → D cheat sheet](docs/cheatsheet.md).

## Screenshots

| | |
|---|---|
| ![Tutorial dashboard](docs/images/tutorial.png) **Sales dashboard** from the [tutorial](docs/tutorial.md): cached CSV, filters, metrics, charts | ![Widgets](docs/images/widgets.png) **Every input widget**: text, numbers, sliders, selects, dates, colors |
| ![Data](docs/images/dataframe.png) **DataFrames**: sortable, searchable tables with CSV export | ![Charts](docs/images/charts.png) **Charts**: line, bar, area, scatter and any Vega-Lite spec |
| ![Data editor](docs/images/data-editor.png) **Data editor**: edit, add and delete rows | ![Plotly](docs/images/plotly.png) **Plotly** figures with selection events |
| ![Chat](docs/images/chat-dark.png) **Chat UI** and **multipage** navigation (dark mode) | ![Dialog](docs/images/dialog.png) **Dialogs, fragments** and partial reruns |
| ![Math and code](docs/images/math-code.png) **LaTeX** (KaTeX) and syntax-highlighted code | ![Map](docs/images/map.png) **Maps** (Leaflet, configurable tiles) |
| ![Layout](docs/images/layout.png) **Layout**: columns, tabs, expanders, containers, popovers | ![Login](docs/images/login.png) **Login**: password users and OIDC single sign-on |
| ![Controls](docs/images/controls.png) **Themed controls**: searchable selects, calendar, time list and color picker (no native browser pop-ups) | ![win95 × paper](docs/images/combo-win95-paper-light.png) Design × scheme: `win95` × `paper` |

**17 design styles × 8 color schemes × light/dark** ([theming](docs/theming.md)): streamlit, terminal, retro,
win95, XP, brutalist, material and glass, plus themed designs with background art and effects (nature, cosmos,
blueprint, notebook, cyberpunk, undersea, synthwave, parchment and art deco), each usable with any color scheme:

![Design styles](docs/images/designs-light.png)

| | |
|---|---|
| ![terminal × solarized](docs/images/combo-terminal-solarized-dark.png) `terminal` × `solarized`, dark | ![win95 × paper](docs/images/combo-win95-paper-light.png) `win95` × `paper` |
| ![cosmos × ocean](docs/images/combo-cosmos-ocean-dark.png) `cosmos` × `ocean`, dark | ![notebook × paper](docs/images/combo-notebook-paper-light.png) `notebook` × `paper` |
| ![blueprint × ocean](docs/images/combo-blueprint-ocean-light.png) `blueprint` × `ocean` | ![synthwave × sunset](docs/images/combo-synthwave-sunset-dark.png) `synthwave` × `sunset`, dark |

## Features

- **Streamlit's programming model:** reruns, widget state, `st.session`, callbacks, forms,
  `st.rerun`/`st.stop`, `cacheData`/`cacheResource`, multipage `st.navigation`, query params.
- **About 70 elements and widgets:**
  - text, markdown (with `:color[...]` and `$math$`), alerts, metrics, JSON, progress, spinner, toast
  - all input widgets, file upload and download, chat input and messages
  - pills, segmented control, feedback
- **Layout:** sidebar, columns, tabs, expanders, containers, popovers, `st.empty`, dialogs,
  status containers, **fragments** with `runEvery` auto-refresh.
- **Data:** tables and charts take a [pandaframe](https://code.dlang.org/packages/pandaframe) `DataFrame` (pandas for D: CSV, JSON, structs; masks, sorting, groupBy, merges, time series).
  - **Tables:** interactive tables with column configuration (formats, colours, heat maps, pinned
    and grouped columns), totals rows, row/cell selection and tree rows (`groupBy`).
  - **Editing and charts:** a data editor with typed column editors; Vega-Lite charts, Plotly,
    maps, images, audio, video.
- **Theming:** 17 design styles (streamlit, terminal, retro, win95, XP, brutalist, material, glass, and the
  themed nature, cosmos, blueprint, notebook, cyberpunk, undersea, synthwave, parchment and art deco) ×
  8 color schemes × light/dark, custom colors and fonts (Streamlit-compatible `[theme]` keys), and a
  viewer appearance menu.
- **Production:**
  - worker threads, so CPU-heavy sessions don't block other users
  - `config.toml` and `secrets.toml` (existing `.streamlit/` files work)
  - base URL path for reverse proxies, origin checks, session limits
  - a Dockerfile, a health endpoint
- **Auth:** sign-up with automatic password hashing (the first account is admin), invites or
  approval, roles (`st.user.hasRole`, `st.requireRole`), a ready-made admin panel (`st.userAdmin()`),
  account page, login throttling, CLI user commands; plus users in `secrets.toml` and OIDC (Google,
  Entra ID, Keycloak, …): [Authentication](docs/authentication.md).
- **App shell and business UI** beyond Streamlit: top navigation with sections, breadcrumbs, a header
  bar, user menu, footer and banners; menu buttons, pagination, cards, stepper, timeline, tags, tree
  select, date ranges, a calendar/schedule grid, KPI trends, feeds, legends, nested dialogs, folding
  sidebar sections with badges, exports built on click and `st.context`:
  [Navigation](docs/navigation.md), [More elements](docs/more-elements.md).
- **Many users at once:** sessions are isolated per tab and run on worker threads. Caches compute a
  value once for everybody, and `blocking(...)` keeps slow drivers from holding up other users. A
  load test runs 100 simultaneous sessions on two threads.
- **Your own UI:** native widgets and elements in plain JavaScript that follow the theme
  ([Custom UI elements](docs/custom-elements.md)), and iframe components compatible with Streamlit's
  component protocol.
- **Extensible:** add your own color schemes, design styles and native widgets, in D or in
  `config.toml`: [Extending](docs/extending.md).
- **JSON API endpoints** next to the UI (FastAPI-style typed REST interfaces via vibe.d), on the same
  port and login, with an optional generated **OpenAPI** document and **Swagger UI** at `/docs`:
  [API endpoints](docs/api-endpoints.md).
- **Testing:** headless `AppTest` for unit tests; Playwright end-to-end tests.
- **Branding:** streamlitd's own favicon by default; set yours per app (`[server] favicon`, `--favicon`) or
  per page (`st.setPageConfig(icon:)` with an icon, emoji, URL or image file; multipage apps show the page icon).
- **SVG icons** as in Streamlit (`icon: ":material/home:"`) for pages, buttons, alerts, cards and
  Markdown, drawn in the theme's colors; only the icons an app uses are built into its binary, and
  apps can add their own: [Icons](docs/icons.md).
- **Small binaries:** Plotly, maps and the API docs are [build options](docs/configuration.md#build-options-dub-versions)
  that only the apps using them carry.

## Documentation

| | |
|---|---|
| [Getting started](docs/getting-started.md) · [Tutorial](docs/tutorial.md) · [Core concepts](docs/concepts.md) | install and first app; a dashboard step by step; reruns, state, callbacks, forms, fragments, caching |
| [Examples](examples/README.md) · [Example apps guide](docs/examples.md) | every example with a screenshot; five larger apps (helpdesk, purchase planning, TODO, Gantt planner, live monitor) and how to structure your own |
| [Elements & widgets](docs/elements-and-widgets.md) · [More elements](docs/more-elements.md) · [Layout](docs/layout.md) · [Navigation](docs/navigation.md) | building pages |
| [Data & tables](docs/data-and-tables.md) · [Charts & media](docs/charts-and-media.md) · [Icons](docs/icons.md) · [Theming](docs/theming.md) | data, charts and looks |
| [Custom UI elements](docs/custom-elements.md) · [Iframe components](docs/custom-components.md) · [Extending](docs/extending.md) · [JSON API endpoints](docs/api-endpoints.md) | your own widgets, schemes, designs and endpoints |
| [Configuration](docs/configuration.md) · [Deployment](docs/deployment.md) · [Docker](docs/docker.md) · [Authentication](docs/authentication.md) · [Custom user stores](docs/custom-user-stores.md) · [Security & performance](docs/security-and-performance.md) · [Testing](docs/testing.md) | running in production |
| [Porting from Python](docs/porting-from-python.md) · [Cheat sheet](docs/cheatsheet.md) · [API reference](docs/api-reference.md) · [Troubleshooting](docs/troubleshooting.md) | reference |
| [Architecture](docs/architecture.md) · [Contributing](docs/contributing.md) | for contributors |

## Requirements

- dub and a D compiler. Tested with LDC 1.36 and DMD 2.114.
- OpenSSL 3 and zlib at runtime, as with every vibe.d app.

## Repository layout

```
source/streamlitd/   the library (server, session, St API, tables, charts, auth, ...)
assets/              frontend: index.html, app.js, style.css, designs.css, vendor/ (bundled JS libraries),
                     fonts/ (design fonts), icons/ (Material Symbols path data)
examples/            runnable apps: hello, widgets, data, multipage, themes, prod, fragments, extras, auth, accounts, tutorial, api, custom, business,
                     and larger ones: helpdesk, planning, todo, gantt, monitor (examples/README.md)
docs/                documentation and screenshots
tests/unit/          headless AppTest suites (dub test)
tests/e2e/           Playwright end-to-end tests, the UI audit and the screenshot script
tests/load/          the load test (many sessions at once)
tests/default-build/ checks that a default build leaves out the opt-in libraries and unused icons
tools/               asset list, icon and font, API docs and doc-snippet generators/checkers
```

## Tests

```sh
./run-tests.sh      # unit tests, the larger examples' tests, the default-build check, doc snippets, e2e tests, load test
```

## License

MIT. Bundled third-party libraries are listed in [assets/vendor/licenses](assets/vendor/licenses/README.md).
