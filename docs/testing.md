# Testing

There are two layers:

1. **`AppTest`**: run your app function headless, without a browser or server. It is fast,
   and runs under `dub test`.
2. **End-to-end tests** with Playwright against the real server, for the frontend.

## Headless tests with `AppTest`

<!-- compile -->
```d
import streamlitd;
import std.conv : to;

void counterApp(St st)
{
    st.session.setDefault("n", 0);
    if (st.button("Add"))
        st.session["n"] = st.session.get!int("n") + 1;
    auto name = st.textInput("Name", "World");
    st.text("Hello " ~ name ~ " " ~ st.session.get!int("n").to!string);
}

unittest
{
    auto at = new AppTest(&counterApp).run();
    assert(at.texts("text") == ["Hello World 0"]);

    at.click("Add").run();
    at.setValue("text_input", "Name", Json("Ann")).run();
    assert(at.texts("text") == ["Hello Ann 1"]);
    assert(at.session.get!int("n") == 1);
}

void app(St st) { counterApp(st); }
mixin StreamlitMain!app;
```

`AppTest` drives the same session engine as the server. Widget values, keys, callbacks, forms,
fragments and dialogs behave as in the browser.

| Method | Purpose |
|---|---|
| `new AppTest(&fn)` | wrap a `void fn(St)` (or a delegate) |
| `.run()` | run until no rerun is pending; returns `this` |
| `.setValue(kind, label, Json)` | change a widget (kinds: `text_input`, `slider`, `selectbox`, `checkbox`, ..., and `custom` for `st.customWidget`); selection widgets take the **index** |
| `.setValueById(id, Json)` | same, by widget id |
| `.widgetId(kind, label)` | a widget's id, e.g. for `setValueById` |
| `.click(label, kind = "button")` | click a button (`"form_submit_button"`, `"download_button"`) |
| `.submitForm(buttonLabel, [id: value])` | submit a form with values |
| `.chat(message)` | submit the chat input |
| `.elements(kind)` | elements of the last run in page order, as `Json` (`heading`, `markdown`, `alert`, `metric`, `dataframe`, `block`, …) |
| `.texts(kind)`, `.markdowns`, `.headings`, `.alerts` | text bodies of an element kind |
| `.widget(kind, label)` | the widget element (`["value"]`, `["options"]`, …); kinds include `menu_button`, `pagination`, `tags_input`, `tree_select`, `date_range_input`, `user_menu` |
| `.customElements(name)` | the custom elements and widgets named `name` (`st.customElement`, `st.customWidget`; see [Custom UI elements](custom-elements.md#testing)) |
| `.exceptions` | errors shown in the page |
| `.messages(type)` | other messages of the last run (`toast`, `navigation`, `set_theme`, …) |
| `.trigger(key, value)` | send a click event to a keyed widget, e.g. `st.calendarGrid` |
| `.paths(block)` | paths of the containers of one kind (`"dialog"`, `"card"`, ...), e.g. to check nesting |
| `.dismissDialog(title)` | close a dialog like the user does with × or Esc (it needs `onDismiss` or `openKey`) |
| `.setContext(RequestContext(...))` | set `st.context` (headers, cookies, address, language, time zone) |
| `.selectRows(key, rows...)`, `.selectGroup(key, path...)` | select rows or a tree group of an `st.dataframe(..., onSelect: "rerun", key: key)` |
| `.loginAs(username, roles, name, email)`, `.logout()` | act as a logged-in user (`st.user`, roles); with `useAccounts`, a user from that store |
| `AppTest.useAccounts(accounts)` | the account service for `st.accounts` and `st.userAdmin` (process-wide; `null` removes it) |
| `.lastStatus` | `RunStatus.ok`, `error`, `stopped` |
| `.runCount()` | runs (full and fragment) started so far, e.g. to check that a fragment reran alone |
| `.session` | the session state |

Element kinds and their fields are the ones the server sends to the browser (see
[Architecture](architecture.md#protocol)). Use `writeln(at.elements())` to inspect them while
writing tests.

Run the tests with `dub test --compiler=ldc2`.

## End-to-end tests (Playwright)

For what only a browser shows (the frontend, pop-ups, layout), drive the running app with
[Playwright](https://playwright.dev). A minimal setup for your own app:

```sh
npm init -y && npm install -D @playwright/test && npx playwright install chromium
```

`playwright.config.js` builds and starts the app, then runs the specs against it:

```js
module.exports = {
  testDir: "./e2e",
  use: { baseURL: "http://127.0.0.1:8601" },
  webServer: {
    command: "dub build -q && ./myapp --port 8601 --quiet",
    url: "http://127.0.0.1:8601/_stcore/health",
    reuseExistingServer: true,
    timeout: 300000,
  },
};
```

`e2e/greet.spec.js`:

```js
const { test, expect } = require("@playwright/test");

// wait until the app has finished `n` runs and nothing is running
const idle = (page, n = 1) => page.waitForFunction((n) => !!document.body &&
  +(document.body.dataset.runs || 0) >= n && document.body.dataset.running === "0", n);

test("greets", async ({ page }) => {
  await page.goto("/");
  await idle(page);
  await page.getByLabel("Your name").fill("Ann");
  await page.getByLabel("Your name").press("Enter");
  await page.getByRole("button", { name: "Greet" }).click();
  await expect(page.getByTestId("st-alert-success")).toHaveText(/Hello Ann/);
});
```

Run them with `npx playwright test`. Useful hooks in the page:

- `document.body.dataset.running` is `"1"` while a run is in progress; `dataset.runs` counts
  finished runs. Wait on them instead of sleeping.
- Elements carry `data-testid="st-<kind>"` (`st-dataframe`, `st-vega-lite`, `st-alert-success`,
  `st-chat-input`, `st-dialog`, …). Widget wrappers also have `data-label`; custom elements have
  `data-testid="st-custom-<name>"`.
- Charts and maps set `data-rendered="1"` when drawn.
- For plain HTTP calls (JSON API endpoints), use Playwright's `request` fixture.

### Driving streamlitd's controls

streamlitd uses its own themed controls instead of native `<select>` / date / time / color inputs, so
Playwright's `selectOption` does not apply. Comboboxes are `getByRole("combobox", { name })`, their
options `#stPopups [role=option]`:

```js
await page.getByRole("combobox", { name: "City", exact: true }).click();
await page.locator("#stPopups [role=option]", { hasText: "Shymkent" }).click();
```

The repository's [`tests/e2e/specs/helpers.js`](../tests/e2e/specs/helpers.js) has ready-made helpers
you can copy:

```js
const { pick, pickMany, setDate, setTime, setColor } = require("./helpers");
await pick(page, "City", "Shymkent");                 // selectbox: open, click the option
await pickMany(page, "Languages", ["Rust", "Go"]);    // multiselect: toggle options, close
await setDate(page, "Day", "2025-01-31");             // type + Enter (the calendar is optional)
await setTime(page, "Time", "14:15");
await setColor(page, "Color", "#123456");             // hex field in the color pop-up
```

streamlitd's own test suite (end-to-end tests of every example, the UI audit, the load test) is
described in [Contributing](contributing.md).
