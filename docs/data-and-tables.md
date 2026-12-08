# Data and tables

## DataFrame

Tables and charts take a [pandaframe](https://code.dlang.org/packages/pandaframe) `DataFrame`: pandas for D,
with typed, nullable columns, the same results and the same printing as pandas. `import streamlitd;` imports
pandaframe too. Its tutorial and cheat sheet (in the package's `docs` folder) cover the whole API; this page
shows what apps use most.

Each column's dtype decides how the browser formats, sorts and edits it: integers, floats, text, booleans,
dates and datetimes; anything else is shown as text. Missing values (`NaN`, `NA`, a missing date) are empty
cells.

### Creating frames

<!-- compile -->
```d
import streamlitd;

struct Sale { string city; int units; double price; Date day; }

void app(St st)
{
    // from structs: one column per field (compile-time introspection)
    auto a = DataFrame.fromStructs([Sale("Almaty", 3, 1.5, Date(2024, 1, 2)), Sale("Astana", 5, 2.0, Date(2024, 1, 3))]);

    // column by column
    auto b = frame("x", [1, 2, 3], "label", ["a", "b", "c"]);
    b = concat([b, frame("x", [4], "label", ["d"])], ignoreIndex: true);

    // from CSV text (or a file: readCsv("sales.csv")) and from JSON records
    auto c = readCsv(Text("name,age,joined\nAnn,31,2024-01-02\nBob,25,2024-02-03\n"), parseDates: ["joined"]);
    auto d = frameFromRecords(parseJsonString(`[{"k": 1, "v": "x"}]`), ["k", "v"]);

    st.write(a, b, c, d);
}

mixin StreamlitMain!app;
```

`readCsv` infers numbers and booleans; name date columns in `parseDates:` (or pass `inferDates: true`).
`frameFromRecords` takes an optional column order, because JSON objects do not keep key order;
`frameFromJsonRows(names, rows)` builds a frame from rows of `Json` values.

### Transforming

pandaframe follows pandas: selections, sorting and grouping return new frames, and `df["col"] = …` sets a
column. Comparisons are methods (`gt`, `eq`, …) because D's comparison operators must return `bool`.

<!-- wrap -->
```d
auto df = frame("region", ["N", "S", "N", "E"], "units", [10, 4, 7, 3], "price", [2.5, 3.0, 2.5, 4.0]);
df["revenue"] = df["units"] * df["price"];

auto big = df[df["units"].gt(5)];                           // a mask
auto north = df.query!(r => r.get!string("region") == "N"); // a D lambda over the rows
auto top = df.sortValues("units", ascending: false).head(2);
auto cols = df[["region", "units"]];
auto byRegion = df.groupBy("region")[["units", "revenue"]].sum(); // keys become the index
long total = df["units"].sum!long;
long[] units = df["units"].toArray!long;
foreach (i, row; df.iterrows)
    st.text(row["region"].toString ~ ": " ~ row["units"].toString);
st.downloadButton("CSV", csvText(df), "data.csv");
```

A frame whose index holds data (a `groupBy` result, `setIndex("day")`) is shown with the index as its first
column(s), and charts use it as the x axis. The plain row numbers that filtering and sorting leave are not
shown. An index level takes its name ("index" when it has none); if a column already has that name, as after
`setIndex("id", drop: false)`, the index column is shown as "id (index)".

streamlitd adds a few helpers for the JSON the browser exchanges (module `streamlitd.dataframe`):
`cellJson(df, row, col)` reads one cell as `Json`, `withJsonRows(df, rows)` appends rows of `Json` values
(converted to the column types), `tableJson(df)` and `recordsJson(df)` give the table and chart payloads, and
`csvText(df, separator, safe)` writes CSV without the index (`safe: true` defuses spreadsheet formulas, as the
table's CSV button does).

## Showing data

<!-- wrap -->
```d
auto df = frame("a", [1, 2, 3], "b", ["x", "y", "z"]);
st.dataframe(df, height: 300, hideIndex: true);   // interactive: sort, search, CSV export
st.table(df.head(2));                               // static table
st.write(df);                                       // same as st.dataframe (a Series too)
st.json(recordsJson(df), expanded: false);
```

![dataframe](images/dataframe.png)

## Column configuration, totals and colours

`columnConfig:` (Streamlit's `column_config`) sets, per column, the header label, a tooltip,
the display format, the width, pinned or hidden, and colours. `totals:` adds a row pinned at the
bottom, and `cellStyle:` colours single cells (the job pandas' Styler does in Python). They work
in `st.dataframe` and `st.table`; `columnConfig` also works in `st.dataEditor`.

<!-- wrap -->
```d
alias C = ColumnConfig;
auto df = frame(
    "region", ["North", "South"],
    "revenue", [12_500.5, 9_800.0],
    "share", [56.0, 44.0],
    "change", [13.6, -5.8],
    "target", [80, 65],
    "updated", ["2026-11-02", "2026-11-05"]);
st.dataframe(df, hideIndex: true, columnConfig: [
    "region":  C.text("Region", pinned: true),
    "revenue": C.number("Revenue", format: "%,.0f", background: "heat", detailColumn: "share", group: "This month"),
    "share":   C.number(format: "%.0f%% of total", hidden: true),   // shown under the revenue
    "change":  C.number("Change", format: "%+.1f%%", color: "sign", help: "vs last month", group: "This month"),
    "target":  C.progress("Target", min: 0, max: 100, format: "%d%%"),
    "updated": C.date("Updated", format: "DD.MM.YYYY"),
], totals: ["region": "Total", "revenue": "sum", "change": "mean"],
   cellStyle: (size_t row, string col, Json v) => col == "change" && v.get!double < -5 ? "bg:error bold" : null);
```

**Column types** (`ColumnConfig.…`):

| Type | Shows | Editor (`dataEditor`) |
|---|---|---|
| `text` | text | text field (`maxChars`, `required`) |
| `number` | formatted number | number field (`min`, `max`, `step`) |
| `date`, `datetime`, `time` | formatted date/time | date picker (`date`) |
| `checkbox` | ✓ | checkbox |
| `select(label, options)` | text | themed drop-down; `required: true` removes the empty choice |
| `progress(label, min, max, format)` | a bar with the value | read-only |
| `link(label, displayText)` | a link (opens in a new tab) | read-only |
| `column(...)` | type from the data; only label, help, width, group | as the data type |
| `hide()` | not shown | — |

The first parameter is always the header `label`, so name the others: `ColumnConfig.select("Priority",
options: ["high", "low"])`. **Common fields:**
- every type: `label`, `help` (a header tooltip), `width` (`"small"`, `"medium"`, `"large"` or pixels),
  and `group` (adjacent columns with the same group share a header above them);
- all but `progress` and `link`: `disabled` (read-only in the editor);
- `text`, `number`, `date`, `datetime` and `column`: `pinned` (stays at the left while scrolling
  sideways; pinned columns move to the front);
- `text` and `number`: `hidden` (also `ColumnConfig.hide()` for any column).

**Formats** change only what is shown; sorting and totals use the values.
- numbers: printf style (`"%d"`, `"%.1f"`, `"%+d"`, `"%,.0f"` with thousands separators,
  `"%.1f%%"`, any text around it), or `"localized"`, `"plain"`, `"percent"` (×100),
  `"compact"` (12.5K), `"dollar"`, `"euro"`, `"scientific"`;
- dates and times: `"DD.MM.YYYY"`, `"MM.YYYY"`, `"YYYY-MM-DD HH:mm"`, `"D MMM YYYY"`, … or
  `"localized"` (the viewer's language).

**Colours** use the theme, so they are readable in every color scheme and in dark mode:
- `color: "sign"` colours positive values green and negative values red (also the sums of tree
  groups and the totals row);
- `color:` and `background:` also take `"success"`, `"warning"`, `"error"`, `"info"`, `"muted"`,
  `"primary"` or a hex colour;
- `background: "heat"` shades from light to the theme's primary colour between the column's
  smallest and largest value (or `min`/`max`);
- `cellStyle` returns tokens for single cells: `"bg:success"`, `"text:error"`, `"bold"`,
  `"italic"`, `"bg:#fff3cd"`, several separated by spaces, or null.

**More:**
- `totals:` takes `"sum"`, `"mean"`, `"min"`, `"max"`, `"count"`, or any other text (shown as
  it is, e.g. `"Total"`). The totals row stays at the bottom while scrolling and sorting, and
  is computed over the rows the search shows.
- `maxHeight: 600` (`st.dataframe` only) lets a table grow with its rows up to that height (`height:` is a fixed
  height).
- In `st.dataframe`, header buttons sort (keyboard: Tab, Enter).
- Column names in `columnConfig` and `totals` are checked: a typo is an error.

## Selecting rows and cells

With `onSelect: "rerun"` a table is a widget: clicking a row reruns the app and `dataframe`
returns the selection (Streamlit's `on_select="rerun"`).

<!-- wrap -->
```d
auto suppliers = frame(
    "name", ["ACME", "Globex", "Initech"],
    "debt", [1_200.0, 650.0, 980.0],
    "guid", ["s1", "s2", "s3"]);
auto sel = st.dataframe(suppliers, onSelect: "rerun", rowKey: "guid", key: "suppliers",
    columnConfig: ["guid": ColumnConfig.hide()]);
if (!sel.empty)
    st.write("Open supplier", sel.keys[0].get!string, "— row", sel.rows[0]);
```

| `selectionMode` | Selects | Returns |
|---|---|---|
| `"single-row"` (default) | one row; clicking it again clears it | `sel.rows`, `sel.keys` |
| `"multi-row"` | rows with checkboxes (and a "select all"); Shift-click selects a range | `sel.rows`, `sel.keys` |
| `"single-cell"` | one cell | `sel.cells[0].row`, `sel.cells[0].column` |

- `sel.rows` are indices into the frame you passed, whatever the viewer's sorting and search.
- `rowKey:` names a column whose values identify the rows, and fills `sel.keys`. The selection
  then also survives the frame being filtered or reordered between runs, and follows the keys: when
  selected rows leave the frame (deleted, filtered out), they leave the selection too, instead of
  their row numbers selecting whatever rows came next. Without a `rowKey`, the selection is cleared
  when the number of rows changes.
- `sel.changed` is true only in the run in which the viewer changed the selection. To open an
  editor for the selected row, check it (or pass `onChange:`), not just `!sel.empty`: a selection
  stays, so the editor would open again on every rerun:
  `if (sel.changed && !sel.empty) st.session["editing"] = sel.keys[0].get!string;`
- Keyboard: Tab into the table, ↑/↓/Home/End move, Space or Enter selects. In `single-cell`
  mode, ←/→ move between cells.
- The selected row keeps the focus after the rerun. A table with a `key` keeps its scroll position
  across reruns (and a tree its open groups).
- In tests, use `at.selectRows("suppliers", 1)` and `at.selectGroup(key, "Ann")` (see
  [Testing](testing.md)).

## Tree rows

`groupBy:` turns a flat frame into a tree that opens and closes, with group values computed by
`totals`:

<!-- wrap -->
```d
auto brands = frame(
    "manager", ["Ann", "Ann", "Bob"],
    "supplier", ["ACME", "Globex", "Initech"],
    "brand", ["Rocket", "Gizmo", "Stapler"],
    "amount", [1_200.0, 980.0, 210.0]);
auto pick = st.dataframe(brands, groupBy: ["manager", "supplier"], expanded: 1, onSelect: "rerun", key: "tree",
    totals: ["brand": "Total", "amount": "sum"]);
if (pick.group.length)
    st.write("Group:", pick.group.join(" › "));    // e.g. ["Ann", "ACME"]
```

- The `groupBy` columns become the levels (they are not shown as columns). Group rows show their
  name, the number of rows, and each column aggregated with its `totals` spec (`sum`, `mean`,
  `min`, `max`, `count`). The `totals` row at the bottom is the grand total.
- **Expanding:**
  - `expanded: n` opens the first `n` levels at first;
  - **Expand all** and **Collapse all** sit above the table;
  - the open groups are remembered across reruns;
  - while searching, groups with matching rows open.
- Sorting orders groups by their aggregated values (or their names, for the first column), and
  rows within their group.
- With `onSelect: "rerun"`, clicking a group row selects it (`pick.group`); its triangle opens
  it. Without `onSelect`, clicking a group row opens or closes it.
- Keyboard: → opens a group (or moves into it), ← closes it (or moves to its parent).

## Editable tables: `st.dataEditor`

<!-- wrap -->
```d
auto todo = frame(
    "task", ["Write code", "Test"],
    "done", [true, false],
    "hours", [3, 1]);
auto edited = st.dataEditor(todo, numRows: "dynamic", disabled: ["task"], key: "todo");
st.write("Hours left:", edited[edited["done"].eq(false)]["hours"].sum());
```

- `numRows: "dynamic"` lets users add and delete rows. `maxRows:` caps the table's size: "+ Add
  row" stops there, and the server ignores rows a client adds beyond it (set it whenever the rows
  end up in a shared store).
- `disabled:` lists read-only columns; `disabledAll: true` makes the whole table read-only.
- Cell editors follow the column type: checkbox for booleans, number input for numbers, date
  picker for dates.
- `columnConfig:` chooses editors and rules: `ColumnConfig.select(label, options)`,
  `number(min:, max:, step:)`, `text(maxChars:, required: true)`, `disabled: true`. Values a
  column does not allow are rejected in the browser and dropped on the server too.
- A frame with an index that holds data (a `groupBy` result, `setIndex("day")`) shows it as read-only
  leading columns, and the edited frame keeps it as its index. Otherwise the result has a fresh `0 .. n-1`
  index.
- The return value is the **edited** frame. The original is not modified.

<!-- wrap -->
```d
auto edited = st.dataEditor(frame("task", ["Write code"], "hours", [3], "priority", ["high"]),
    numRows: "dynamic", key: "plan", columnConfig: [
        "hours": ColumnConfig.number("Hours", min: 0, max: 24),
        "priority": ColumnConfig.select("Priority", ["high", "normal", "low"], required: true),
    ]);
```

![data editor](images/data-editor.png)
