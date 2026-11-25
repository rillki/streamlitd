# Navigation and the app shell

Multipage apps and their navigation (sidebar or top bar, sections, breadcrumbs), the app shell around
the pages (header bar, footer, banners, user menu, header controls), query parameters, page configuration,
favicon and logo. The containers *inside* a page are in [Layout](layout.md).

## Multipage apps

<!-- compile -->
```d
import streamlitd;

void home(St st)
{
    st.title("Home");
    st.pageLink("reports", "Go to reports", ":material/bar_chart:");
    if (st.button("Open settings"))
        st.switchPage("Settings");
}

void reports(St st) { st.title("Reports"); }
void settings(St st) { st.title("Settings"); }

void app(St st)
{
    st.setPageConfig(title: "My app");
    auto page = st.navigation([
        Page(&home, "Home", ":material/home:"),
        Page(&reports, "Reports", ":material/bar_chart:"),           // URL: /reports
        Page(&settings, "Settings", ":material/settings:", "config"), // custom URL path: /config
    ]);
    // code here runs on every page (shared header, auth checks, ...)
    page.run(st);
}

mixin StreamlitMain!app;
```

- The first page (or the one with `isDefault: true`) is served at `/`. The others get a URL
  slug of their title, or the given `urlPath`.
- `st.switchPage` takes a page's URL path (`"config"`) or its title (`"Settings"`); `st.pageLink` takes
  the URL path.
- `navigation(..., position: "hidden")` hides the sidebar menu, for apps that navigate only
  with `pageLink`/`switchPage`.
- Deep links (`/reports`) and the browser back/forward buttons work.
- Widgets with a `key` keep their value when the viewer leaves the page and comes back (in
  Streamlit, apps have to copy such values into session state themselves). Widgets without a key
  start over. `st.resetWidgets("key", ...)` forgets values on purpose, e.g. after saving a
  form.
- `Page(..., badge: "3")` shows a small counter next to the page, e.g. unread messages.
- `Page(..., roles: ["admin"])` makes a page for users with one of these roles (streamlitd only).
  Others don't see it in the navigation. Opening its URL sends anonymous visitors to the login
  page and shows other users an error. If the default page is not for them, the first page they
  may open takes its place at `/` ([Roles](authentication.md#roles)).
- `navigation(pages, sections: "collapsible")`:
  - sidebar sections fold;
  - the section of the current page is open;
  - a folded section shows the sum of its pages' badges.

### Top navigation and sections

`position: "top"` puts the page links in a bar at the top of the page instead of the sidebar.
Pages with the same `section` are grouped: under a small heading in the sidebar, or in a dropdown
in the top bar (like Streamlit's `st.navigation({"Reports": [...]})`). Keep a section's pages next
to each other.

<!-- no-compile -->
```d
auto page = st.navigation([
    Page(&home, "Home", ":material/home:"),
    Page(&sales, "Sales", ":material/payments:", section: "Reports"),
    Page(&stock, "Inventory", ":material/inventory_2:", section: "Reports"),
    Page(&settings, "Settings", ":material/settings:"),
], position: "top");
```

On narrow screens (phones) the top bar shows the current page's title instead; it opens one menu
with every page, grouped by section. Links and menus work with the keyboard (↓ opens a section,
arrows move, Enter opens the page, Esc closes) and Ctrl/Cmd-click opens a page in a new tab.

### Breadcrumbs

<!-- wrap -->
```d
st.breadcrumbs();                                        // from st.navigation: Home › Reports › Sales
st.breadcrumbs(["Customers", "ACME", "Invoices"], ["customers"]);  // explicit trail
```

Without arguments, the trail is built from `st.navigation` (call it first): the default page, the
page's section, then the page itself. With arguments, each item that has a URL path is a link to
that app page (a page's `urlPath`); the others are plain text. The last item is the current position.

## App shell: header bar, footer and banners

Besides the main area and the sidebar, a page has three more places to draw into (streamlitd only):

<!-- wrap -->
```d
st.banner("**Maintenance** tonight from 22:00 to 23:00.", "warning");   // above the main content
if (st.topbar.button("Help"))                                            // right side of the header bar
    st.toast("Read the docs at ...");
st.footer.caption("ACME Analytics · version 1.4 · © 2026");             // under the main content
```

- **`st.topbar`** is a container in the header bar, next to the rerun and settings buttons. It is
  meant for a few small items: buttons, `menuButton`, `userMenu`. When it has content (or the
  navigation is at the top), the header bar gets a background in every design.
- **`st.footer`** is a container under the main content of every page. Like the sidebar, it is
  hidden while empty.
- **`st.banner(body, type, dismissible, key, icon)`** shows a notice across the top of the main
  content (`type`: `info`, `success`, `warning`, `error`; the body is Markdown). A viewer can
  close a dismissible banner; it then stays closed in that browser tab until its text changes,
  or, with a `key`, until the key changes (so fixing a typo does not show it again).

Draw them in the code that runs for every page (before or after `page.run(st)`), so they appear
on all pages.

### User menu

<!-- wrap -->
```d
auto picked = st.userMenu(["Profile", "Billing", "-", "Help"]);
if (picked == "Profile")
    st.switchPage("profile");
```

`st.userMenu` shows the signed-in user in the header bar: their picture (OIDC `picture` claim) or
initials, and their name. It opens a menu with your items (`"-"` is a separator), **Account
settings** (for accounts in the user store: name, email and password on `/auth/account`; turn it
off with `account: false`) and **Log out** (`logout: false` hides it).
It returns the item picked in this run, otherwise null, like a button. Signed out, it shows a
**Log in** button; without `[auth]` configured it shows nothing. See [Authentication](authentication.md).
`rerun: true` and `appearance: true` add **Rerun** and **Appearance…** items (see below).

### Header controls: rerun and appearance

The header's rerun button (rerun the app) and gear button (the viewer's [appearance panel](theming.md#the-viewer-appearance-menu))
can stay there, move into one ⋮ menu, or leave the header so the app places them itself.

```toml
# .streamlitd/config.toml
[ui]
rerunButton = "menu"       # "header" (default) | "menu" | "hidden"
settingsButton = "hidden"  # "header" (default) | "menu" | "hidden"
rerunShortcut = true       # the R key reruns the app, also when the button is hidden
```

- **`header`:** the icon in the header (the default).
- **`menu`:** a ⋮ button in the header with **Rerun** and **Appearance…**. It shows only the
  items set to `menu`.
- **`hidden`:** not in the header. Place them yourself, wherever you like:

<!-- wrap -->
```d
st.setPageConfig(rerunButton: "hidden", settingsButton: "hidden");   // this app only (default: [ui])
st.sidebar.settingsButton();                  // "Appearance" with a gear: opens the panel next to it
st.footer.rerunButton("Refresh data", ":material/sync:");   // reruns the whole app
st.userMenu(["Profile"], rerun: true, appearance: true);   // or as user-menu items
```

The appearance panel opens next to whatever opened it (also inside a popover or dialog) and stays
inside the window; Esc or a click elsewhere closes it.

**Other ways to set it:**
- environment: `STREAMLITD_UI_RERUNBUTTON`, `STREAMLITD_UI_SETTINGSBUTTON`,
  `STREAMLITD_UI_RERUNSHORTCUT`;
- command line: `--rerun-button`, `--settings-button`, `--no-rerun-shortcut`;
- `st.setPageConfig(rerunButton:, settingsButton:)` overrides `[ui]` until changed.

When the app does not let viewers change the appearance at all (`[theme] allowSwitch = false`,
`allowThemeSwitch: false`), the gear button, its menu item and `st.settingsButton()` are not shown anywhere.

## Query parameters

<!-- wrap -->
```d
auto qp = st.queryParams;
auto tab = qp.get("tab", "overview");     // ?tab=details
if (st.button("Show details"))
    qp["tab"] = "details";                 // updates the browser URL (no reload)
if ("debug" in qp)
    st.write("debug mode");
```

## Page configuration

<!-- wrap -->
```d
st.setPageConfig(title: "Sales", icon: ":material/monitoring:", layout: Layout.wide,
    initialSidebarState: "expanded", colorScheme: "ocean");
```

`icon` sets the browser-tab favicon. It can be an [icon](icons.md) (`":material/monitoring:"`, drawn in
the color scheme's primary color), an emoji (`"📈"`), an `http(s)://` or `data:` URL, or a
**local image file** such as `"assets/logo.png"`; streamlitd serves the file itself. The wide layout uses the full browser width.

## Favicon

![the default streamlitd favicon](images/favicon.png)

Which icon a page shows, from highest priority to lowest:

1. **The app sets it in a run**: `st.setPageConfig(icon: ...)` or `st.setFavicon(...)`.
2. **The current page's icon** in a multipage app (`Page(&fn, "Reports", ":material/bar_chart:")`), when the app sets none.
3. **The app-wide favicon** from `[server] favicon = "logo.svg"`, `--favicon logo.svg` or
   `STREAMLITD_SERVER_FAVICON`. It is also served at `/favicon.ico`.
4. **streamlitd's own icon** (above), shipped as SVG, PNG, Apple touch icon and `.ico`.

<!-- wrap -->
```d
st.setFavicon(":material/rocket_launch:");              // icon
st.setFavicon("🚀");                                    // emoji
st.setFavicon("https://dlang.org/favicon.ico");         // URL
st.setFavicon(cast(const(ubyte)[]) `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><circle cx="5" cy="5" r="5" fill="teal"/></svg>`, "image/svg+xml");
```

## Logo

<!-- wrap -->
```d
st.logo("https://dlang.org/images/dlogo.svg", link: "https://dlang.org");
```

The logo appears at the top of the sidebar. While the sidebar is hidden (the app draws nothing
into it) or collapsed, it appears in the top-left corner of the page instead.
