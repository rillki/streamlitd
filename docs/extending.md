# Extending streamlitd: your own color schemes, design styles and widgets

An app can add three kinds of things to streamlitd, either in D code or in `config.toml`:

| What | D code | `config.toml` |
|---|---|---|
| [Color scheme](#color-schemes) (a palette, light and dark) | `registerColorScheme(...)` | `[theme.schemes.<name>]` |
| [Design style](#design-styles) (the shape of the UI, as CSS) | `registerDesign(...)` | `[theme.designs.<name>]` |
| [Native element or widget](custom-elements.md) (rendered by your JavaScript) | `registerElement(...)` | `[elements.<name>]` |

They behave like the built-in ones: they appear in the viewer's appearance menu, work with
`Theme(...)`, `[theme] scheme`/`design` and `--color-scheme`/`--design`, and custom widgets work with
keys, `st.session`, callbacks, forms and fragments.

`examples/custom` uses all of them: the scheme `acme` and the element `badge` are registered in
D, and the scheme `dusk`, the design `neon` and the widget `rating` come from its config file.

**When to register.** Everything is registered before the server starts: in D, in a module
constructor (`shared static this()`) or in your own `main` before `serve`/`runMain`; config entries
are registered at startup. Registering later throws, because each browser tab receives the lists
when it connects. Names use `a-z`, `0-9`, `_` and `-`, and must not repeat a built-in name
(`colorSchemeNames()`, `designNames()`). The built-in designs now include the themed `nature`,
`cosmos`, `blueprint`, `notebook`, `cyberpunk`, `undersea`, `synthwave`, `parchment` and `artdeco`:
an app that registered a design under one of these names has to rename it (startup fails with
"already exists").

**Trust.** Design CSS and element JavaScript run in the app's own page, with full access to it.
Only register code you wrote or trust. Like streamlitd's own `static/` files, they are served
without a login even with `[auth] required`, so don't put secrets or private data in them; pass
data through `props` instead. Third-party UI is safer in `st.components.html` or in a `url:`
[iframe component](custom-components.md) on another origin: components the app serves itself share
its origin.

## Color schemes

A scheme is a set of [theme tokens](theming.md#custom-colors-and-fonts) for light and for dark mode.
Give only what differs: the rest comes from a `base` scheme (`streamlit` by default).

<!-- compile -->
```d
import streamlitd;

shared static this()
{
	ThemeTokens both;                 // applies to light and dark mode
	both.primaryColor = "#0055aa";
	both.chartColors = ["#0055aa", "#ff8800", "#22aa55", "#aa3377", "#33bbee"];
	ThemeTokens dark;                 // wins over `both` in dark mode
	dark.primaryColor = "#4d9fff";
	dark.backgroundColor = "#0b1220";
	registerColorScheme("acme", "Acme Corp", both: both, dark: dark);   // base: "streamlit"
}

void app(St st) { st.title("Acme dashboard"); }

mixin StreamlitMain!app;
```

The same in `config.toml`:

```toml
[theme]
scheme = "acme"                 # make it the app's default

[theme.schemes.acme]
label = "Acme Corp"
base = "streamlit"              # tokens not given come from here
primaryColor = "#0055aa"        # both modes
chartColors = ["#0055aa", "#ff8800", "#22aa55"]

[theme.schemes.acme.dark]
primaryColor = "#4d9fff"
backgroundColor = "#0b1220"
```

- Colors are `#rgb` or `#rrggbb`. `linkColor` follows `primaryColor` unless you set it.
- `font`, `headingFont` and `codeFont` accept font stacks, and in config also Streamlit's
  `"sans serif"`, `"serif"` and `"monospace"`.
- Text contrast is checked as for the built-in schemes: text, links and text on primary-colored
  buttons are adjusted to reach 4.5:1 (see [Theming](theming.md#accessibility)).

## Design styles

A design changes the shape of the UI: borders, shadows, corners, fonts, chrome. It has two parts:

- **data:** a name and label, and optionally fonts, a corner radius and chart settings that the
  design forces (`DesignStyle`);
- **CSS:** rules that are all scoped by `:root[data-design="<name>"]`.

<!-- compile -->
```d
import streamlitd;

shared static this()
{
	DesignStyle neon;
	neon.name = "neon";
	neon.label = "Neon";
	neon.description = "Glowing outlines";
	neon.headingFont = fontMono;
	neon.baseRadius = "6px";
	neon.strokeWidth = 2.5;         // chart line width
	registerDesign(neon, css: `
:root[data-design="neon"] .st-btn { border: 1px solid var(--primary);
  box-shadow: 0 0 8px color-mix(in srgb, var(--primary) 45%, transparent); }
.dc-preview[data-design="neon"] .dc-btn { box-shadow: 0 0 5px var(--primary); }`);
	// or: registerDesign(neon, cssPath: "styles/neon.css");
}

void app(St st) { st.button("Glow"); }

mixin StreamlitMain!app;
```

```toml
[theme.designs.neon]
label = "Neon"
description = "Glowing outlines"
css = "styles/neon.css"         # relative to the working directory
headingFont = "monospace"
baseRadius = "6px"
strokeWidth = 2.5               # also barRadius, gridDash = [2, 3]
```

Rules for the CSS:

- **Scope every rule** with `:root[data-design="<name>"]`, so the design never changes the others.
  Unscoped rules are reported as a warning at startup. `@media`, `@supports`, `@keyframes` and
  `@font-face` are fine.
- **Take colors from the scheme tokens** (`--primary`, `--primary-strong`, `--on-primary`, `--bg`,
  `--bg2`, `--text`, `--text-muted`, `--border`, `--widget-bg`, `--chart-1` … `--chart-10`) and
  mix them with `color-mix()`, so the design works with every scheme in light and dark mode.
- **The menu card**: rules for `.dc-preview[data-design="<name>"]` and its `.dc-bar`, `.dc-btn` and
  `.dc-input` draw the design's preview card in the appearance menu.
- The classes the built-in designs use (`.st-btn`, `.st-input`, `.form`, `details.expander`,
  `.alert`, `.metric`, …) are listed in `assets/designs.css`; `assets/designs.css` is also the best
  source of examples. [Theming](theming.md#writing-your-own-design) explains the conventions.

## Native elements and widgets

Your own widgets and display elements, drawn by JavaScript you register, are explained step by step
in [Custom UI elements](custom-elements.md): the renderer, its styles, registering it in D or in
`[elements.<name>]`, `st.customWidget!T` and `st.customElement`, testing and debugging.

In short:

<!-- compile -->
```d
import streamlitd;

shared static this()
{
	registerElement("rating", jsPath: "ui/rating.js", cssPath: "ui/rating.css");
}

void app(St st)
{
	int stars = st.customWidget!int("rating", "Your rating", 3, Json(["max": Json(5)]), key: "stars");
	st.write("Rated", stars);
}

mixin StreamlitMain!app;
```

```js
// ui/rating.js
StreamlitD.registerElement("rating", {
  render(box, el, api) { /* draw into box; api.setValue(v) sends a value */ return { update(el) {} }; },
});
```
