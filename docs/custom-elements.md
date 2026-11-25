# Custom UI elements

When the built-in elements and widgets are not enough, add your own. This page shows, step by step,
how to write a **native element**: a widget or display element drawn by your own JavaScript directly
in the page, that looks and behaves like streamlitd's own (theme, design, forms, keys, callbacks).

`examples/custom` is the complete, running version of everything here.

## Which tool to use

| You want to… | Use | Runs |
|---|---|---|
| show a bit of your own, trusted HTML | `st.html("<b>…</b>")` | in the page, no scripts |
| show HTML/JS someone else wrote, isolated | `st.components.html(…)` ([iframe components](custom-components.md#static-html-and-iframes)) | sandboxed iframe |
| reuse a Streamlit component, or a UI built with React/Vue and its own build | `declareComponent` ([iframe components](custom-components.md)) | iframe, Streamlit protocol |
| **your own widget or element that fits in with the rest** (rating, color swatch picker, gauge, signature pad…) | **`registerElement` + `st.customWidget` / `st.customElement`** (this page) | in the page |
| change how existing elements look | a [design style](extending.md#design-styles), or `st.html("<style>…</style>")` | CSS |

Native elements are the right choice for UI you write yourself: they follow the color scheme, light/dark
mode and the design style through CSS variables, keep focus and state across reruns, work in forms
and fragments, and their values arrive in D like any widget's. Iframe components are the right choice
for existing Streamlit components and UIs with their own build. They are **not** a sandbox: components
served by the app (`path:`, `html:`) share its origin and can reach the page; only `st.components.html`
(and a `url:` component on another origin) is kept apart ([security](custom-components.md#security)).

## Step by step: a star-rating widget

### 1. The files

```
myapp/
├── dub.json
├── app.d
└── ui/
    ├── rating.js     the renderer (browser)
    └── rating.css    its styles (optional)
```

### 2. The renderer: `ui/rating.js`

The script calls `StreamlitD.registerElement(name, { render })` once. `render(box, el, api)` draws the
element into `box` (an empty container). It may return an object with `update` and `destroy`, both
optional ([how rendering works](#how-rendering-works)):

```js
// A star-rating widget: st.customWidget!int("rating", label, default, props: {"max": 5}).
StreamlitD.registerElement("rating", {
  render(box, el, api) {
    box.appendChild(api.label());                    // the standard widget label (help, labelVisibility)
    const row = document.createElement("div");
    row.className = "rating";
    row.setAttribute("role", "radiogroup");
    row.setAttribute("aria-label", el.label);
    box.appendChild(row);
    let stars = [];
    let value = el.value;                            // the current value from the server

    function build() {
      const max = (el.props && el.props.max) || 5;   // props: the JSON object given in D
      row.replaceChildren();
      stars = [];
      for (let i = 1; i <= max; i++) {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "rating-star";
        b.textContent = "★";
        b.setAttribute("role", "radio");
        b.setAttribute("aria-label", i + " of " + max);
        // draw the new value at once, then send it: the app reruns (in a form: on submit)
        b.addEventListener("click", () => { value = i; draw(); api.setValue(i); });
        row.appendChild(b);
        stars.push(b);
      }
      draw();
    }
    function draw() {
      stars.forEach((b, i) => {
        b.classList.toggle("on", i < value);
        b.setAttribute("aria-checked", String(i + 1 === value));
        b.disabled = !!el.disabled;
      });
    }
    build();
    return {
      // each run that draws it again: the element as the server sent it now (same node, so focus
      // stays); the label made by api.label() is redrawn for you
      update(e) {
        const rebuild = JSON.stringify(e.props) !== JSON.stringify(el.props);
        el = e;
        value = e.value;
        row.setAttribute("aria-label", e.label);
        if (rebuild) build(); else draw();
      },
    };
  },
});
```

### 3. Its styles: `ui/rating.css`

Use the theme's CSS variables, so the widget follows every color scheme, both modes and the design
style. Prefix your class names: element CSS applies to the whole page (`.rating-…`, not `.star`).

```css
.rating { display: flex; gap: .15rem; }
.rating-star { background: none; border: 0; padding: 0 .1rem; font-size: 1.7rem; line-height: 1; cursor: pointer; color: var(--border); }
.rating-star.on { color: var(--primary); }
.rating-star:focus-visible { outline: 2px solid var(--primary); outline-offset: 2px; border-radius: var(--radius); }
.rating-star:disabled { cursor: default; opacity: .5; }
```

Useful variables: `--primary`, `--primary-strong` with `--on-primary` (text on it), `--primary-ink`
(primary-colored text), `--bg`, `--bg2`, `--widget-bg`, `--text`, `--text-muted`, `--border`,
`--radius`, `--font`, `--chart-1` … `--chart-10`.

### 4. Register it

Either in D, before the server starts (in `shared static this()` or in your own `main` before
`serve`/`runMain`):

<!-- compile -->
```d
import streamlitd;

shared static this()
{
	// read from files at startup (paths relative to the working directory)
	registerElement("rating", jsPath: "ui/rating.js", cssPath: "ui/rating.css");
}

void app(St st) { st.customWidget!int("rating", "Your rating", 3, key: "stars"); }

mixin StreamlitMain!app;
```

or compiled into the binary, so nothing has to be copied next to it. Add `"stringImportPaths": ["ui"]`
to `dub.json`, then:

<!-- no-compile -->
```d
registerElement("rating", js: import("rating.js"), css: import("rating.css"));
```

**Or** in `.streamlitd/config.toml`, without D code:

```toml
[elements.rating]
js = "ui/rating.js"             # required: it registers the renderer
css = "ui/rating.css"           # optional
```

Use one of the two for a name, not both: registering a name twice stops the app at startup
("already registered"). Paths in `config.toml` are relative to the working directory, like all
paths there.

### 5. Use it

<!-- compile -->
```d
import streamlitd;

shared static this() { registerElement("rating", jsPath: "ui/rating.js", cssPath: "ui/rating.css"); }

void app(St st)
{
	int stars = st.customWidget!int("rating", "How do you like it?", 3, Json(["max": Json(5)]),
		key: "stars", help: "Click a star");
	st.write("You picked", stars, "of 5 stars.");

	auto f = st.form("review");                    // in a form: the value arrives with Submit
	auto inForm = f.customWidget!int("rating", "Rate the form", 0, Json(["max": Json(10)]));
	if (f.formSubmitButton("Submit"))
		st.success("Thanks!");
}

mixin StreamlitMain!app;
```

`st.customWidget!T(name, label, default_, props, key, onChange, disabled, help, labelVisibility, trigger)`:

- **Give `T` explicitly** (`customWidget!int`), so named arguments such as `key:` work.
- The value from the browser is decoded into `T` (anything vibe.d can read from JSON: numbers,
  strings, arrays, structs). A value that doesn't decode, from the browser or from `st.session[key]`,
  gives `default_`.
- `props` (a JSON object) reaches the renderer as `el.props`.
- The widget's **identity** is its name, label, props and form, or its `key`. When the identity
  changes the element starts over (`default_`, a fresh `render`). Give a `key` to keep the value
  while the label or props change; the value is then also in `st.session[key]`. A label change on a
  keyed widget reaches `update`, and the labels made by `api.label()` (and `data-label`) are redrawn
  for you.
- `onChange` runs before the app, as for built-in widgets; inside a [fragment](concepts.md#fragments)
  a new value reruns only the fragment.
- `trigger: true` makes a button-like widget: `api.trigger(v)` makes `customWidget` return `v` for
  that one run and `default_` on every other run. Triggers act at once, also inside a form (like
  `st.button`).
- An unregistered name throws, so a typo shows up as an error in the app.

## A display-only element

`st.customElement(name, props)` draws something without a value. The example's badge:

```js
// A small label: st.customElement("badge", {"text": "beta", "tone": "primary"}). Display only.
// Its classes are prefixed ("acme-"): element CSS applies to the whole page, and streamlitd's own
// st.badge already uses .badge.
StreamlitD.registerElement("badge", {
  render(box, el, api) {
    const span = document.createElement("span");
    box.appendChild(span);
    const draw = (e) => {
      span.className = "acme-badge acme-badge-" + ((e.props && e.props.tone) || "primary");
      span.innerHTML = api.markdown((e.props && e.props.text) || "");   // inline Markdown, as in labels
    };
    draw(el);
    return { update: draw };
  },
});
```

```css
/* ui/badge.css — "acme-" because st.badge already uses .badge */
.acme-badge { display: inline-block; padding: .1rem .55rem; border-radius: 999px; font-size: .8rem; font-weight: 600; }
.acme-badge-primary { background: var(--primary-strong); color: var(--on-primary); }
.acme-badge-muted { background: var(--bg2); color: var(--text-muted); border: 1px solid var(--border); }
```

<!-- wrap -->
```d
st.customElement("badge", Json(["text": Json("beta"), "tone": Json("primary")]));
```

One renderer can serve both kinds: `el.id` is set only for widgets, so a renderer can show a
read-only version when it is missing (take the value from `el.props` then).

## How rendering works

- **`render(box, el, api)`** runs when the element first appears, and again when its identity
  changes. Build the DOM here.
- **`update(el)`** runs on every run that draws the element again, with the element as the server
  sent it in this run, even when nothing changed. (A [fragment](concepts.md#fragments) rerun draws
  only the fragment, so elements outside it get no call.) Compare and redraw only what differs (the rating rebuilds its stars
  only when `props` change). Because the node stays, focus and scroll position stay too.
- **Without `update`,** the element is drawn again from scratch on every run: simpler, but focus
  inside it is lost and any state it keeps in the browser is reset.
- **`destroy()`** runs before the node is removed or rebuilt: stop timers, remove listeners on
  `window`/`document`.
- **Values:** call `api.setValue(v)` with a JSON value. Outside a form, the app reruns at once. Inside a
  form, the value is held until Submit and `setValue` doesn't rerun, so draw the new value yourself
  before calling `setValue` (as the rating does). Reruns before Submit pass the held value in
  `el.value`.
- **Order of loading:** each element's script is loaded as its own file. Elements that arrive before
  their renderer is registered are drawn as soon as it is.

## Theme, icons and design styles

- CSS variables update by themselves when the viewer switches the scheme, mode or design.
- For drawing on a canvas, read colors with `api.theme.token("--primary")`, and redraw in
  `api.onTheme((theme) => …)`, which is called after every change.
- `api.theme` is `{ mode, scheme, design, token(name) }`; `mode` is `"light"` or `"dark"`.
- `StreamlitD.icon(spec)` returns an element for an [icon](icons.md) (`":material/star:"`, any icon set
  your app has, an image URL or an emoji; `null` for none). `:set/name:` icons are drawn in the text
  color; images and emoji keep their own colors.
- A design style can restyle your element, like the example's `neon` design:
  `:root[data-design="neon"] .rating-star.on { text-shadow: 0 0 8px var(--primary); }`.

## Testing

**Headless, with [`AppTest`](testing.md):** custom widgets have the kind `"custom"`.

<!-- wrap -->
```d
auto at = new AppTest(&app).run();
assert(at.customElements("rating").length == 2);          // the props and values sent
at.setValue("custom", "How do you like it?", Json(5)).run();
assert(at.markdowns[0] == "You picked `5` of 5 stars.");
```

`at.widget("custom", label)` returns the element as sent, `at.click(label, "custom")` sends `true` to
a trigger widget. The browser script is not run by `AppTest`.

**In the browser, with Playwright:** the element's container has `data-testid="st-custom-<name>"`,
`data-element="<name>"` and, for widgets, `data-label="<label>"`:

```js
const w = page.locator('[data-testid="st-custom-rating"][data-label="How do you like it?"]');
await w.getByRole("radio", { name: "4 of 5" }).click();
```

## When something goes wrong

| Symptom | Cause |
|---|---|
| The app fails at startup | a registration error: an invalid name, an unreadable file, both `js` and `jsPath` (or `css` and `cssPath`), no JS, or a duplicate name; the message says which |
| An error where `registerElement` is called: *must be called before the server starts* | registering after the server started; register in `shared static this()` or in `main` before the server |
| An error in the app: *custom widget "x" was not registered (registerElement or [elements.x])* | `st.customWidget`/`st.customElement` with a name that was never registered (or a typo) |
| A red box: *Custom element "x" has no renderer* | its script didn't load, has a syntax error, threw while loading, or never called `StreamlitD.registerElement("x", …)` |
| A red box: *Custom element "x" failed in render()* (or `update()`) | your renderer threw; the box replaces this element only |
| `api.setValue: "x" is not a widget` in the console | `setValue`/`trigger` on a `st.customElement` |

The details are in the browser's console. One element's broken script never stops the others: each
has its own file.

## Reference

**`el`** (the element as sent by the server):

| Field | Meaning |
|---|---|
| `element` | the registered name |
| `kind` | `"custom"` |
| `props` | the `props` object from D (`{}` when none) |
| `id` | the widget id (widgets only; missing for `st.customElement`) |
| `value` | the current value (widgets only; not sent for `trigger: true` widgets) |
| `label`, `labelVisibility`, `disabled` | as given in D (widgets only) |
| `help` | the help text, when given |
| `form`, `fragment` | the ids of the enclosing form and fragment, when there is one (widgets only) |

**`api`:**

| Member | Meaning |
|---|---|
| `setValue(v)` | send a new value (JSON); the app reruns, or the form keeps it until Submit (widgets only) |
| `trigger(v)` | for `trigger: true` widgets: rerun once with `v` (`true` when left out) |
| `label(forId?)` | the standard widget label element (with help and `labelVisibility`) |
| `markdown(text)` | inline Markdown as an HTML **string** (as used for labels) |
| `theme` | `{ mode, scheme, design, token(name) }` |
| `onTheme(fn)` | `fn(theme)` after the scheme, mode or design changed |

**`StreamlitD`** (global): `registerElement(name, { render })`, `icon(spec)`, `version` (1).

**Names** use `a-z`, `0-9`, `_` and `-`, and must not repeat another element's name.

**Serving.** Each element's script is served as `_stcore/ext/<name>.js` and all element and design CSS
as one `_stcore/ext.css`, both with a content hash in the URL and cached for a year. Like streamlitd's
own static files they are served **without a login**, even with `[auth] required`: never put secrets or
private data in them; pass data through `props`. They run in the app's page with full access to it,
so only register code you wrote or trust. Third-party code is safer in `st.components.html` or in a
`url:` [iframe component](custom-components.md) on another origin.
