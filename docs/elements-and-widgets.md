# Elements and widgets

The everyday building blocks: text, alerts, metrics, progress, and the input widgets. They work as in
Streamlit, with D types. The [cheat sheet](cheatsheet.md) maps every Streamlit call to its D name; the
[API reference](api-reference.md) lists every parameter. Elements that Streamlit doesn't have (menu
button, pagination, cards, tree select, calendar grid, …) are in [More elements](more-elements.md).

## Text

<!-- wrap -->
```d
st.title("Sales");                                  // also header(), subheader() with divider: "blue"
st.markdown("**Bold**, `code`, [links](https://dlang.org), :red[colored] and :primary[accent] text, $x^2$");
st.caption("Small, muted text");
st.text("Fixed-width text, shown as typed");
st.code("auto x = 42;", language: "d");
st.latex(`\int_0^1 x^2\,dx = \frac{1}{3}`);
st.write("Anything:", 42, 3.14, ["a", "b"]);      // several values, each shown its own way
st.badge("New", color: "green");
st.divider();
```

- Markdown supports GitHub-flavored Markdown, `:color[text]` (`red`, `orange`, `green`, `blue`,
  `violet`, `gray`, `rainbow`, `primary`), `:color-badge[text]`, `$math$`, and [icons](icons.md)
  (`:material/home:`).
- Raw HTML in Markdown is shown as text unless `unsafeAllowHtml: true`. **Text that users typed** is
  Markdown too: wrap it in `escapeMarkdown` when others will see it
  ([why](security-and-performance.md#user-text-in-markdown)).
- `st.html("<b>…</b>")` shows trusted HTML in the page; for more, see
  [Custom UI elements](custom-elements.md#which-tool-to-use).

## Alerts, toasts and effects

<!-- wrap -->
```d
st.success("Saved");
st.info("Data is refreshed every hour", icon: ":material/schedule:");
st.warning("3 rows were skipped");
st.error("Could not reach the database");
st.toast("Copied", icon: ":material/check:");      // a short message in the corner
st.banner("Maintenance tonight at 22:00", type: "warning"); // across the top of the page
st.balloons();                                     // also st.snow()
```

An exception thrown by the app is shown in the page with its message and stack trace;
`st.exception(e)` shows one you caught.

## Metrics

<!-- wrap -->
```d
auto c = st.columns(3);
c[0].metric("Revenue", "$12.4k", "+8%", border: true);
c[1].metric("Users", 1830, "-2%");                      // a delta starting with "-" is a decrease
c[2].metric("Latency", "120 ms", "-14 ms", deltaColor: "inverse"); // here lower is better
st.metric("Orders", 412, "+5%", chartData: [380.0, 395, 390, 405, 412], chartType: "area");
```

`deltaColor` is `"normal"`, `"inverse"` or `"off"`. `chartData` adds a small trend chart, `caption` a
line under it ([KPI with a trend](more-elements.md#kpi-with-a-trend)).

## Progress and spinners

Show progress while a run is busy; the page updates as the run goes on.

<!-- wrap -->
```d
auto bar = st.progress(0, "Importing…");
foreach (i; 0 .. 10)
{
    st.sleep(0.1);                 // the work; st.sleep yields to other sessions
    bar.progress((i + 1) * 10, "Importing… " ~ ((i + 1) * 10).to!string ~ "%");
}
{
    auto sp = st.spinner("Computing totals…");   // shown until `sp` goes out of scope
    st.sleep(0.5);
}
st.spinner("Saving…", { st.sleep(0.2); });      // or around a block
st.success("Done");
```

`progress` takes `0..100` (int) or `0.0..1.0` (double). For work that outlives a run (a background
job), see [Updates driven by events](concepts.md#updates-driven-by-events).

## Input widgets

Each widget returns its current value. The app reruns when the viewer changes it.

<!-- wrap -->
```d
string name = st.textInput("Name", "World", placeholder: "Your name");
string pwd = st.textInput("Password", type: "password");
string bio = st.textArea("Bio", height: 120, maxChars: 500);
int age = st.numberInput("Age", 30, minValue: 0, maxValue: 120);
double weight = st.numberInput("Weight (kg)", 70.5, step: 0.5, format: "%.1f");
int level = st.slider("Level", 0, 100, 25, format: "%d%%");       // shows 25%
double[2] range = st.slider("Price", 0.0, 100.0, [20.0, 80.0], step: 1.0);
bool agree = st.checkbox("I agree");
bool dark = st.toggle("Dark mode");
string color = st.radio("Color", ["Red", "Green", "Blue"], index: 1, horizontal: true);
string city = st.selectbox("City", ["Almaty", "Astana", "Shymkent"]);
string[] langs = st.multiselect("Languages", ["D", "Rust", "Go"], ["D"]);
string size = st.selectSlider("Size", ["S", "M", "L"], 1);
auto day = st.dateInput("Day");
auto time = st.timeInput("Time");
string pick = st.colorPicker("Color", "#ff4b4b");
if (st.button("Save", type: "primary", icon: ":material/save:"))
    st.success("Saved " ~ name);
```

**Common parameters:** `key` (see below), `help` (a `?` tooltip), `onChange` (a callback that runs
before the app), `disabled`, and `labelVisibility`: `"visible"`, `"hidden"` (keeps the space) or
`"collapsed"` (no space).

**Formats.** `slider` and `numberInput` take a printf-style `format`, as in Streamlit: `%d`, `%.1f`,
`%,.0f` (thousands separators), `%+d` (with sign), `%e`; `%%` is a percent sign. A number input shows
only the number part (`"%d%%"` → `25`), because the field holds a plain number.

**No selection.** `selectbox(..., index: -1)` starts empty and returns `null` until the viewer picks
something (`placeholder:` sets the hint). `pills` and `segmentedControl` start empty by default;
`required: true` keeps one option always selected.

**Typed options.** The `…Of!T` variants take options of any type and return the picked value as `T`;
`formatFunc` turns a value into its label:

<!-- wrap -->
```d
struct City { string name; int population; }
auto cities = [City("Almaty", 2_200_000), City("Astana", 1_400_000)];
City c = st.selectboxOf!City("City", cities, formatFunc: (City x) => x.name);
st.write(c.name, c.population);
```

`radioOf`, `selectboxOf`, `multiselectOf`, `selectSliderOf`, `pillsOf` and `segmentedControlOf` exist.

**Choices as buttons, and feedback.**

<!-- wrap -->
```d
string period = st.pills("Period", ["Day", "Week", "Month"], index: 1);
string[] tags = st.pillsMulti("Tags", ["bug", "ui", "docs"]);
string view = st.segmentedControl("View", ["List", "Board"], index: 0, required: true);
auto rating = st.feedback("stars");                  // -1 until picked, then 0..4
if (rating >= 0) st.write("Thanks for", rating + 1, "stars");
```

### Reacting to changes

- **Read the return value** in each run: enough for most apps.
- **`onChange`** runs once, before the app, in the run the value changed: for side effects that must
  not repeat (logging, saving, resetting other widgets).
- **`key`** gives a widget a stable identity and puts its value in `st.session[key]`, so other code (or
  a callback) can read or set it. A keyed widget keeps its value while it isn't drawn, e.g. on another
  page or in a branch the app skips. (Tabs always draw all their content.) Widgets without a key start over when they are not drawn in a run.
- **`st.resetWidgets("name", "age")`** forgets keyed widgets' values, so they show their defaults
  again, e.g. after saving a form.
- Buttons are true for one run only ([why](concepts.md#buttons-are-true-once)). Tables
  report selections with a `changed` flag that is true only in the run of the change
  ([Selecting rows](data-and-tables.md#selecting-rows-and-cells)).

[Core concepts](concepts.md) explains reruns, widget identity and session state in depth; forms, which
send several widgets at once, are in [Layout](layout.md#forms).
