# Contributing

How streamlitd's own repository is tested and generated. For testing *your* app, see
[Testing](testing.md); for how streamlitd works inside, see [Architecture](architecture.md).

## Running the tests

`run-tests.sh` runs everything. In order:
- the library's unit tests;
- the unit tests of the larger examples;
- the default-build check: `tests/default-build` is built without dub versions, and its binary must
  not contain Swagger UI, Plotly, Leaflet or icons the app doesn't use; its `dub test` checks that
  `st.plotlyChart` and `st.map` show an error naming the missing [build option](configuration.md#build-options-dub-versions);
- the doc snippets;
- the end-to-end tests;
- the load test.

```sh
./run-tests.sh
DC=dmd ./run-tests.sh   # with DMD instead of LDC (default: ldc2); DC applies to every step
```

Playwright uses the Chromium in `~/.cache/ms-playwright`, or `CHROMIUM_PATH`.

Never run two suites at once (say LDC and DMD): they share dub's build cache.

## End-to-end tests

`tests/e2e/playwright.config.js` builds every example and starts it on its own port, then the specs in
`tests/e2e/specs/` drive a real browser:

| Port | App |
|---|---|
| 8701–8711 | `hello`, `widgets`, `data`, `multipage`, `themes`, `prod` (under `/app`), `fragments`, `extras`, `auth`, `tutorial`, `api` |
| 8712 | `api` again, under the base path `/sub`, with `--api-docs=false` |
| 8713, 8714 | `custom`, `accounts` |
| 8715, 8716 | `hello` with the header controls in a menu, and hidden |
| 8717–8722 | `business`, `helpdesk`, `planning`, `monitor`, `todo`, `gantt` |
| 8790 | a mock OpenID Connect provider (`fixtures/mock-oidc.js`) |

The apps with logins and data files start from a fresh temporary folder on each run. Shared helpers
(`open`, `rerun`, `waitIdle`, `pick`, `designNames`, …) are in `tests/e2e/specs/helpers.js`.

## UI audit

`tests/e2e/specs/ui-audit.spec.js` opens the design gallery in every design style the app offers × light/dark (plus three
other color schemes, a 390 px phone viewport and the other example apps, including the top navigation with an
open section menu, a report page with breadcrumbs, menu button and pagination, and the widgets' **More** tab
with the tree select and the date-range calendar open). In each state it checks:

- the settings panel, every pop-up type, and the dialog;
- elements clipped by an `overflow` ancestor;
- text overflowing buttons, chips, tabs, cards and options;
- values cut off inside inputs;
- horizontal page scroll;
- pop-ups, panels and dialogs leaving the viewport;
- header buttons or pop-ups covered by other layers;
- WCAG text contrast;
- that every interaction (clicks that open pop-ups) still works.

Findings fail the test and are written to `test-results/ui-audit-*.md` / `.json`, with screenshots of the
failing states in `test-results/ui-audit/`. The checker (`specs/audit.js`) can be used from any spec:
`const findings = await audit(page, "state name");`.

## Load test

`tests/load/load.mjs` opens many sessions at once against `tests/load/app.d` with Node's built-in
WebSocket and checks:
- every session sees only its own values (no cross-talk);
- while one session runs a 1.5 s `blocking` call, the others' runs still finish quickly;
- a `cacheData` value that all sessions ask for at once is computed once;
- one `refreshFragments` reaches every session.

```sh
(cd tests/load && dub build --compiler=ldc2)
node tests/load/load.mjs --sessions 200 --threads 4   # prints latencies; exits 1 on a failure
```

`./run-tests.sh` runs it with 100 sessions at the end (`LOAD=0 ./run-tests.sh` skips it).
`tests/e2e/specs/multiuser.spec.js` also has three browsers use one app at the same time.

## Screenshots

`tests/e2e/screenshots.js` regenerates `docs/images/` (the examples must be built, e.g. by a test run);
`ONLY=themes`, `tutorial`, `data` or `examples` regenerates a part. Then `tools/optimize_images.py`
builds the design and scheme contact sheets and shrinks the images. It rewrites every image, so restore
the ones you didn't mean to change.

## Repository tools

| Tool | Purpose |
|---|---|
| `run-tests.sh` | the whole test suite ([above](#running-the-tests)) |
| `tools/gen_assets.py` | regenerate the embedded asset list |
| `tools/gen_icons.py` | regenerate the bundled Material Symbols (`assets/icons/material/`) |
| `tools/gen_fonts.py` | subset the design fonts into `assets/fonts/` |
| `tools/gen_favicon.js` + `tools/gen_favicon.py` | render `assets/favicon.svg` to the PNG / Apple touch / `.ico` favicons |
| `tools/gen_api_docs.py` | regenerate `docs/api-reference.md` |
| `tools/check_doc_snippets.py` | compile every D snippet in `docs/` and check links |
| `tests/e2e/screenshots.js` + `tools/optimize_images.py` | regenerate `docs/images/` |
