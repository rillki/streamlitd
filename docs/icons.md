# Icons

Every `icon` parameter takes the name of an SVG icon, written as in Streamlit:

<!-- no-compile -->
```d
if (st.button("Save", icon: ":material/save:"))
    st.toast("Saved", ":material/check_circle:");
auto page = st.navigation([Page(&home, "Home", ":material/home:"), Page(&reports, "Reports", ":material/bar_chart:")]);
```

The icons are [Material Symbols](https://fonts.google.com/icons) (Rounded, Apache-2.0). They take
the color of the text around them, so they follow every design style, color scheme and dark mode.
The app serves them itself (`/_stcore/icon/material/<name>.svg`), so no font or CDN is involved.

Icons work inside Markdown and labels too, as in Streamlit: `st.markdown(":material/info: Read
this first")`, `st.tabs([":material/bar_chart: Charts", ":material/table: Data"])`, pills options,
button and expander labels. `escapeMarkdown` turns them off in text that users typed.

Other values still work wherever an icon goes:

| Value | Shown as |
|---|---|
| `":material/home:"` | the SVG icon, in the text color |
| `"🚀"` | the emoji or character, as text |
| `"assets/logo.svg"`, `"assets/logo.png"` | the image file, served by the app, in its own colors |
| `"https://…/logo.svg"`, `"data:image/…"` | the image, in its own colors |

## Only the icons an app uses are built in

The full set has about 3,900 icons. A binary carries only:

- **the built-in set**: about 100 icons that are always there (`coreIconNames`). These are the
  icons streamlitd's own UI uses (alerts, menus, the header buttons, feedback), plus common ones
  for pages and actions: `home`, `dashboard`, `settings`, `person`, `group`, `search`, `bar_chart`,
  `monitoring`, `calendar_month`, `table`, `list`, `notifications`, `mail`, `chat`, `add`, `edit`,
  `delete`, `download`, `upload`, `filter_list`, `lock`, `help`, `payments`, `inventory_2`,
  `local_shipping`, `rocket_launch`, …
- **the icons the app names with `icon!`**: write `icon!":material/<name>:"` instead of the plain
  string, and that one icon is compiled in.

<!-- no-compile -->
```d
st.button("Launch", icon: icon!":material/flight_takeoff:");
auto pg = st.navigation([Page(&tickets, "Tickets", icon!":material/confirmation_number:")]);
```

`icon!` returns the same string, so it fits any `icon` parameter. A misspelt name fails the build
with "there is no Material Symbol …". An icon that is neither built in nor named with `icon!`
shows as an empty space, and the server logs once: `icon :material/x: is not compiled in`.

Names that the app builds at run time, or Streamlit code ported with plain strings, can be listed
once with `bundleIcons!`:

<!-- compile -->
```d
import streamlitd;
import std.algorithm : countUntil;

// compiled in once; the app picks one at run time
static immutable stateIcons = bundleIcons!(":material/hourglass_empty:", ":material/block:",
    ":material/verified:");

void app(St st)
{
    auto state = st.radio("State", ["Waiting", "Blocked", "Verified"]);
    st.badge(state, stateIcons[["Waiting", "Blocked", "Verified"].countUntil(state)]);
}
```

Browse the names at <https://fonts.google.com/icons> (choose the *Rounded* style). The name is the
lower-case one with underscores, e.g. `shopping_cart`. `hasIcon(":material/x:")` tells whether an
icon is available in the running app.

## Your own icons

Put SVG files under `views/icons/<set>/<name>.svg` in the app, add the folder to the string
import paths in `dub.json`, and refer to them as `:<set>/<name>:`:

```json
"stringImportPaths": ["views"]
```

<!-- no-compile -->
```d
st.setPageConfig(title: "Acme", icon: icon!":acme/logo:");      // views/icons/acme/logo.svg
st.button("Ship", icon: icon!":acme/truck:");
```

Draw them for a 24×24 or similar square `viewBox` and leave out `fill` colors: the icon is used as
a mask and takes the text color (an SVG file given by path instead, `icon: "assets/logo.svg"`,
keeps its own colors). SVG made at run time is added with `registerIcon`:

<!-- wrap -->
```d
registerIcon("acme/dot", `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><circle cx="5" cy="5" r="4"/></svg>`);
st.badge("Online", ":acme/dot:", "green");
```

Icons are served from the app's own address, so they are checked: the file must be an `<svg>`
without scripts, event handlers (`onload=`…) or references to other files (`href` and `url()`
may only point to `#ids` inside the file). `icon!` fails the build and `registerIcon` throws
otherwise.

## Custom elements

Elements written in JavaScript ([Extending](extending.md)) draw the same icons with
`StreamlitD.icon(":material/star:")`, which returns an element (or null for no icon).
