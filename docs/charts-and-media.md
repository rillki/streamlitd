# Charts, maps and media

Charts (simple charts, Vega-Lite, Plotly), maps, images, audio, video, and file upload and download.
The `DataFrame` type and tables are in [Data and tables](data-and-tables.md).

## Simple charts

The four simple chart types take a frame plus optional `x`, `y` (one or more columns), `color`
and `height`. They render with Vega-Lite, which is bundled, and follow the active
[design style](theming.md).

<!-- wrap -->
```d
auto df = frame(
    "day", [1, 2, 3, 4],
    "sales", [10.0, 14, 9, 17],
    "costs", [7.0, 8, 8, 9],
    "team", ["A", "B", "A", "B"]);

st.lineChart(df, x: "day", y: ["sales", "costs"]);        // several series → legend
st.areaChart(df, x: "day", y: ["sales", "costs"], stack: false);
st.barChart(df, x: "team", y: ["sales"], horizontal: true);
st.scatterChart(df, x: "costs", y: ["sales"], color: "team", size: "day");
st.lineChart(df, x: "day", y: ["sales"], color: "#ff4b4b", height: 200, xLabel: "Day", yLabel: "€");
```

- Without `x`, the index is used: a `groupBy` result is plotted against its keys, a date index gives a time
  axis, and plain row numbers are used otherwise. With a two-level index and one series, the first level is
  the x axis and the second the color; with more levels or series, the x axis shows the labels joined
  ("North / apple").
- A `Series` works too: its values are drawn against its index, and its name labels the y axis ("value"
  without one).
- Without `y`, every numeric column except `x` (and `color`) is used.
- Several `y` columns become several series only without `color`. With `color`, only the first of
  `y` (or the first numeric column) is drawn: a column name splits it into a series per value, a
  `#hex` color draws it in that color. For several series in your own colors, set the scheme's chart
  colors ([Theming](theming.md)) or use a [Vega-Lite](#vega-lite) spec.
- `height` is 350 px unless given.
- `stack: false` puts the bars of several series side by side (areas overlap).
- Date and time columns become time axes, shown in the viewer's time zone; times within one day get
  clock labels (`14:05:30`), e.g. for a live chart of the last minutes.
- Line and scatter charts support zoom and pan with the mouse wheel and drag.

Series and grouped frames:

<!-- wrap -->
```d
auto sales = series([10.0, 14, 9, 17], index: dateRange("2026-11-01", periods: 4), name: "sales");
st.lineChart(sales);                                          // a time axis from the date index
auto orders = frame("region", ["N", "S", "N"], "product", ["a", "a", "b"], "qty", [3, 5, 2]);
st.barChart(orders["region"].valueCounts());                  // one bar per region
st.barChart(orders.groupBy(["region", "product"])[["qty"]].sum()); // x: region, color: product
```

![charts](images/charts.png)

## Vega-Lite

Pass any [Vega-Lite](https://vega.github.io/vega-lite/) spec. If you give a frame, it becomes
the spec's data:

<!-- wrap -->
```d
auto df = frame("product", ["A", "B", "C"], "revenue", [5.0, 3, 2]);
st.vegaLiteChart(`{
    "mark": {"type": "arc", "innerRadius": 50},
    "encoding": {
        "theta": {"field": "revenue", "type": "quantitative"},
        "color": {"field": "product", "type": "nominal"}
    }
}`, df);
```

Altair users can export their chart with `chart.to_json()` and pass the result here.

## Plotly

Plotly is a [build option](configuration.md#build-options-dub-versions): add
`"versions": ["StreamlitdPlotly"]` to the app's `dub.json`. Without it, `st.plotlyChart` shows an
error that names this line.

<!-- wrap -->
```d
auto sel = st.plotlyChart(`{
    "data": [{"type": "scatter", "mode": "markers", "x": [1, 2, 3], "y": [4, 1, 6]}],
    "layout": {"title": {"text": "Plotly in D"}}
}`, key: "plt", onSelect: "rerun");
if (sel.type == Json.Type.object)
    st.write("Selected points:", sel["points"].length);
```

- The figure is plain Plotly JSON. In Python, `fig.to_json()` produces it, so existing figures
  can be ported by building the same JSON in D or by loading it from a file.
- `theme: "streamlit"` (the default) applies the active design style and color scheme: fonts, colors and
  transparent background. Pass `theme: null` for Plotly's default look.
- `onSelect: "rerun"` makes the chart a widget. Clicking or lasso-selecting reruns the app, and the
  call returns `{"points": [{curveNumber, pointIndex, x, y}, ...]}`.
- plotly.js (about 4.5 MB) is then bundled, and only loaded by pages that use it.

![plotly](images/plotly.png)

## Maps

Maps are a [build option](configuration.md#build-options-dub-versions) too:
`"versions": ["StreamlitdMaps"]` in the app's `dub.json` builds Leaflet in.

<!-- wrap -->
```d
auto cities = frame(
    "city", ["Almaty", "Astana"],
    "lat", [43.2389, 51.1694],
    "lon", [76.8897, 71.4491],
    "radius_m", [40_000.0, 30_000]);
st.map(cities, size: "radius_m", color: "#0068c9", height: 400);
```

- The latitude and longitude columns are detected automatically (`lat`/`latitude`,
  `lon`/`lng`/`long`/`longitude`), or can be named with `latitude:` and `longitude:`.
- `size` names a column with the radius in meters; `radius:` sets one radius for all points.
- `color` is a hex color or a column of hex colors.
- `zoom:` fixes the zoom level; by default the map fits all points.

Tiles come from OpenStreetMap by default, which needs internet access in the **browser**. For
offline or internal use, point the map at your own tile server:

```toml
# .streamlitd/config.toml
[map]
tileUrl = "https://tiles.internal.example.com/{z}/{x}/{y}.png"
attribution = "© Internal maps"
```

![map](images/map.png)

## Images, audio, video, files

<!-- wrap -->
```d
st.image("https://dlang.org/images/dlogo.svg", caption: "From a URL", width: 120);
st.image(cast(const(ubyte)[]) `<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40"><circle cx="20" cy="20" r="18" fill="red"/></svg>`);
st.audio("https://example.com/sound.mp3");       // a URL or a local path; or bytes with a MIME type
st.video("data/intro.mp4");

if (auto f = st.fileUploader("Upload a CSV", ["csv"]))
{
    auto df = readCsv(Text(f.text));
    st.write(f.name, "has", df.length, "rows");
}
foreach (f; st.fileUploaderMulti("Images", ["png", "jpg"]))
    st.image(f.bytes, caption: f.name);

st.downloadButton("Download report", "a,b\n1,2\n", "report.csv", "text/csv");

// built only when clicked, not on every run (e.g. a large Excel export)
DataFrame buildReport() { return frame("a", [1, 2]); }
st.downloadButton("Export", () => csvText(buildReport()), "report.csv", "text/csv");
```

With a function instead of data, the file is built when the viewer clicks, on a thread of its own,
so a slow export neither slows down every run nor holds up other users. The link works while the
button is on the page; it does not rerun the app.

**Text people typed, opened in Excel.** A cell such as `=HYPERLINK("http://…")` runs as a formula
when the CSV is opened in a spreadsheet ("CSV injection"). `csvText(df, ',', true)` puts a `'` before
text that starts with `=`, `+`, `-`, `@`, Tab or CR (numbers stay as they are). Use it for exports
of data that users typed: ticket titles, names, comments.
The "CSV" download button of the tables applies the same rule to its exports.

The upload limit is set by `--max-upload-mb` or `[server] maxUploadSize` (default 200 MB).
