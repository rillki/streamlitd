/// Charts rendered with Vega-Lite (bundled).
module streamlitd.charts;

import std.algorithm : canFind, map, filter;
import std.array : array, replace, join;
import vibe.data.json;

import pandaframe : DataFrame, ColumnKind, frame, Agg;
import streamlitd.dataframe;
import streamlitd.util;

/// Name of the synthetic index field used when `x` is not given.
enum indexField = "(index)";

/// Escape a field name for Vega-Lite field references.
string vlField(string name)
{
	return name.replace(`\`, `\\`).replace(".", `\.`).replace("[", `\[`).replace("]", `\]`);
}

private string vlType(ColumnKind t, string mark)
{
	final switch (t)
	{
		case ColumnKind.integer:
		case ColumnKind.number:
			return mark == "bar" ? "ordinal" : "quantitative";
		case ColumnKind.date:
		case ColumnKind.datetime:
			return "temporal";
		case ColumnKind.boolean:
		case ColumnKind.text:
		case ColumnKind.object:
			return "nominal";
	}
}

/// Do the first few values of a column look like times or dates ("14:05", "14:05:30",
/// "2026-11-20", "2026-11-20T14:05:30Z")?
package bool timeLikeColumn(Json records, string field)
{
	size_t seen;
	foreach (Json r; records)
	{
		auto v = r[field];
		if (v.type != Json.Type.string)
			continue;
		if (!looksLikeTime(v.get!string))
			return false;
		if (++seen == 5)
			break;
	}
	return seen > 0;
}

package bool looksLikeTime(string s) pure nothrow @safe
{
	import std.ascii : isDigit;
	// does `s` at `i` match `pat`, where 9 = a digit and anything else = itself?
	bool at(size_t i, string pat)
	{
		if (i + pat.length > s.length)
			return false;
		foreach (k, c; pat)
			if (c == '9' ? !s[i + k].isDigit : s[i + k] != c)
				return false;
		return true;
	}
	bool clock(size_t i, out size_t end)
	{
		size_t h = at(i, "99:99") ? 2 : at(i, "9:99") ? 1 : 0;
		if (!h)
			return false;
		end = i + h + 3;
		if (at(end, ":99"))
		{
			end += 3;
			if (end < s.length && s[end] == '.')
				for (end++; end < s.length && s[end].isDigit; end++) {}
		}
		return true;
	}
	size_t e;
	if (clock(0, e))
		return e == s.length;
	if (!at(0, "9999-99-99"))
		return false;
	if (s.length == 10)
		return true;
	if (s[10] != 'T' && s[10] != ' ')
		return false;
	if (!clock(11, e))
		return false;
	if (e == s.length)
		return true;
	if (s[e] == 'Z')
		return e + 1 == s.length;
	return (at(e, "+99:99") || at(e, "-99:99")) && e + 6 == s.length
		|| (at(e, "+9999") || at(e, "-9999")) && e + 5 == s.length;
}

unittest
{
	foreach (t; ["14:05", "9:05", "14:05:30", "14:05:30.125", "2026-11-20", "2026-11-20T14:05:30Z",
			"2026-11-20 14:05", "2026-11-20T14:05:30+05:00"])
		assert(looksLikeTime(t), t);
	foreach (t; ["", "Jan", "14", "1405", "14:5", "2026-11", "2026-11-20x", "ACME 14:05", "14:05pm"])
		assert(!looksLikeTime(t), t);
	assert(timeLikeColumn(parseJsonString(`[{"t": "14:05:30"}, {"t": null}, {"t": "14:05:31"}]`), "t"));
	assert(!timeLikeColumn(parseJsonString(`[{"t": "14:05"}, {"t": "later"}]`), "t"));
	assert(!timeLikeColumn(parseJsonString(`[{"t": null}]`), "t"));
}

/// Build a Vega-Lite spec for the simple chart elements.
Json buildChartSpec(string mark, DataFrame df, string x, string[] y, string color, int height,
	string xLabel, string yLabel, bool stack = true, bool horizontal = false, string size = null)
{
	// a frame whose index holds data (a groupBy result) is plotted against it, as Streamlit does
	if (x.length == 0 && hasLabels(df))
	{
		immutable levels = df.index.isMulti ? df.index.nlevels : 1;
		df = shownFrame(df);
		auto lv = df.columns[0 .. levels];
		if (y.length == 0) // the values: numeric columns other than the index levels
			y = df.columns[levels .. $].filter!(c => c != color &&
				(columnKindOf(df, c) == ColumnKind.integer || columnKindOf(df, c) == ColumnKind.number)).array;
		if (levels == 1)
			x = lv[0];
		else if (levels == 2 && y.length == 1 && color.length == 0)
		{
			x = lv[0]; // two levels, one series: the first on x, the second as colour
			color = lv[1];
		}
		else
		{
			// the labels joined, as text: "North / apple"
			auto parts = lv.map!(n => columnJson(df, n)).array;
			auto text = new string[df.length];
			foreach (i; 0 .. df.length)
				text[i] = parts.map!(p => p[i].type == Json.Type.string ? p[i].get!string : p[i].toString).join(" / ");
			x = lv.join(" / ");
			while (df.columns.canFind(x))
				x ~= " (index)";
			df = df.copy();
			df[x] = text;
		}
	}
	// data as records, with an index column when x is not given
	auto values = recordsJson(df);
	string xf = x;
	ColumnKind xt = ColumnKind.integer;
	if (xf.length == 0)
	{
		xf = indexField;
		foreach (size_t i, ref Json r; values)
			r[indexField] = i;
	}
	else
		xt = columnKindOf(df, xf);

	if (y.length == 0)
		y = df.columns.filter!(c => c != x && c != color &&
			(columnKindOf(df, c) == ColumnKind.integer || columnKindOf(df, c) == ColumnKind.number)).array;

	string xType = xf == indexField ? (mark == "bar" ? "ordinal" : "quantitative") : vlType(xt, mark);
	// text like "14:05:30" on a line or area chart: each distinct string is a category, so
	// samples with the same label stack; a time axis needs SysTime/Date values
	if (xType == "nominal" && mark != "bar" && xt == ColumnKind.text && timeLikeColumn(values, xf))
	{
		import streamlitd.calendar : logOnce;
		logOnce(`chart x column "` ~ x ~ `" holds text that looks like times or dates; pass SysTime/Date values for a time axis`);
	}

	auto enc = Json.emptyObject;
	auto xEnc = jo("field", vlField(xf), "type", xType, "title", xLabel.length ? xLabel : (xf == indexField ? null : xf));
	if (xType == "nominal" || xType == "ordinal")
		xEnc["sort"] = Json(null);
	// times within a day (a live chart's last minutes): clock labels, not Vega's ".800"-style ticks
	if (xt == ColumnKind.datetime && xf != indexField && df.length)
	{
		import std.algorithm : maxElement, minElement;
		auto ts = values[].map!(r => r[xf]).filter!(j => j.type == Json.Type.string).map!(j => j.get!string)
			.filter!(v => v.length >= 10).array;
		if (ts.length && ts.maxElement[0 .. 10] == ts.minElement[0 .. 10])
			xEnc["axis"] = jo("format", "%H:%M:%S", "labelOverlap", true);
	}
	auto transforms = Json.emptyArray;
	Json yEnc;
	bool multi = color.length == 0 && y.length > 1;
	if (multi)
	{
		transforms ~= jo("fold", y.map!(c => vlField(c)).array, "as", ["series", "value"]);
		yEnc = jo("field", "value", "type", "quantitative", "title", yLabel.length ? yLabel : null);
		enc["color"] = jo("field", "series", "type", "nominal", "title", null, "sort", y);
	}
	else
	{
		string yf = y.length ? y[0] : "value";
		yEnc = jo("field", vlField(yf), "type", "quantitative", "title", yLabel.length ? yLabel : yf);
		if (color.length)
		{
			if (color.length && color[0] == '#')
				enc["color"] = jo("value", color);
			else
				enc["color"] = jo("field", vlField(color), "type", "nominal", "title", color);
		}
	}
	if (mark == "area" || mark == "bar")
		yEnc["stack"] = stack ? Json("zero") : Json(null);
	if (horizontal)
	{
		enc["y"] = xEnc;
		enc["x"] = yEnc;
	}
	else
	{
		enc["x"] = xEnc;
		enc["y"] = yEnc;
	}
	// unstacked bars of several series stand side by side (like Streamlit's stack=False)
	if (mark == "bar" && !stack && "color" in enc && "field" in enc["color"])
	{
		auto off = jo("field", enc["color"]["field"], "type", "nominal");
		if ("sort" in enc["color"])
			off["sort"] = enc["color"]["sort"];
		enc[horizontal ? "yOffset" : "xOffset"] = off;
	}
	if (size.length)
		enc["size"] = jo("field", vlField(size), "type", "quantitative", "title", size);

	auto tooltip = Json.emptyArray;
	tooltip ~= xEnc;
	if (multi)
	{
		tooltip ~= jo("field", "series", "type", "nominal", "title", "series");
		tooltip ~= jo("field", "value", "type", "quantitative", "title", "value");
	}
	else
		tooltip ~= yEnc;
	enc["tooltip"] = tooltip;

	Json markJ;
	if (mark == "line")
		markJ = jo("type", "line", "point", false);
	else if (mark == "area")
		markJ = jo("type", "area", "line", true, "opacity", 0.6);
	else if (mark == "point")
		markJ = jo("type", "circle", "size", 60);
	else
		markJ = jo("type", mark);

	auto spec = jo(
		"$schema", "https://vega.github.io/schema/vega-lite/v5.json",
		"width", "container",
		"height", height > 0 ? height : 350,
		"data", jo("values", values),
		"mark", markJ,
		"encoding", enc);
	if (transforms.length)
		spec["transform"] = transforms;
	if (mark == "line" || mark == "point")
		spec["params"] = [jo("name", "grid", "select", "interval", "bind", "scales")];
	return spec;
}

/// Chart elements mixed into `St`.
mixin template Charts()
{

	private void chartImpl(string mark, DataFrame df, string x, string[] y, string color, int height,
		string xLabel, string yLabel, bool stack, bool horizontal, bool useContainerWidth, string size = null)
	{
		auto spec = buildChartSpec(mark, df, x, y, color, height, xLabel, yLabel, stack, horizontal, size);
		if (!useContainerWidth)
			spec.remove("width");
		emit(jo("kind", "vega_lite", "spec", spec, "fullWidth", useContainerWidth));
	}

	/// `st.line_chart`
	void lineChart(DataFrame df, string x = null, string[] y = null, string color = null, int height = 0,
		string xLabel = null, string yLabel = null, bool useContainerWidth = true)
	{
		chartImpl("line", df, x, y, color, height, xLabel, yLabel, false, false, useContainerWidth);
	}

	/// `st.area_chart`
	void areaChart(DataFrame df, string x = null, string[] y = null, string color = null, int height = 0,
		string xLabel = null, string yLabel = null, bool stack = true, bool useContainerWidth = true)
	{
		chartImpl("area", df, x, y, color, height, xLabel, yLabel, stack, false, useContainerWidth);
	}

	/// `st.bar_chart`
	void barChart(DataFrame df, string x = null, string[] y = null, string color = null, int height = 0,
		string xLabel = null, string yLabel = null, bool stack = true, bool horizontal = false,
		bool useContainerWidth = true)
	{
		chartImpl("bar", df, x, y, color, height, xLabel, yLabel, stack, horizontal, useContainerWidth);
	}

	/// `st.scatter_chart`
	void scatterChart(DataFrame df, string x = null, string[] y = null, string color = null, string size = null,
		int height = 0, string xLabel = null, string yLabel = null, bool useContainerWidth = true)
	{
		chartImpl("point", df, x, y, color, height, xLabel, yLabel, false, false, useContainerWidth, size);
	}

	// a Series as a frame of one column, named after it ("value" when it has no name); its index is the x axis
	private static DataFrame seriesFrame(imported!"pandaframe.series".Series s)
	{
		return s.toFrame(s.name.length ? s.name : "value");
	}

	/// `st.line_chart` of a Series: its values against its index (a date index gives a time axis).
	void lineChart(imported!"pandaframe.series".Series s, string color = null, int height = 0, string xLabel = null,
		string yLabel = null, bool useContainerWidth = true)
	{
		lineChart(seriesFrame(s), null, null, color, height, xLabel, yLabel, useContainerWidth);
	}

	/// `st.area_chart` of a Series.
	void areaChart(imported!"pandaframe.series".Series s, string color = null, int height = 0, string xLabel = null,
		string yLabel = null, bool stack = true, bool useContainerWidth = true)
	{
		areaChart(seriesFrame(s), null, null, color, height, xLabel, yLabel, stack, useContainerWidth);
	}

	/// `st.bar_chart` of a Series (e.g. `df["region"].valueCounts()`).
	void barChart(imported!"pandaframe.series".Series s, string color = null, int height = 0, string xLabel = null,
		string yLabel = null, bool horizontal = false, bool useContainerWidth = true)
	{
		barChart(seriesFrame(s), null, null, color, height, xLabel, yLabel, true, horizontal, useContainerWidth);
	}

	/// `st.scatter_chart` of a Series.
	void scatterChart(imported!"pandaframe.series".Series s, string color = null, int height = 0, string xLabel = null,
		string yLabel = null, bool useContainerWidth = true)
	{
		scatterChart(seriesFrame(s), null, null, color, null, height, xLabel, yLabel, useContainerWidth);
	}

	/// `st.vega_lite_chart` — any Vega-Lite spec; if `data` is given it becomes the spec's data.
	void vegaLiteChart(Json spec, DataFrame data = null, bool useContainerWidth = true)
	{
		auto s = spec.clone;
		if (data !is null)
			s["data"] = jo("values", recordsJson(data));
		if (useContainerWidth && s["width"].type == Json.Type.undefined)
			s["width"] = "container";
		emit(jo("kind", "vega_lite", "spec", s, "fullWidth", useContainerWidth));
	}

	/// ditto, spec as JSON text.
	void vegaLiteChart(string spec, DataFrame data = null, bool useContainerWidth = true)
	{
		vegaLiteChart(parseJsonString(spec), data, useContainerWidth);
	}

	/// ditto, with a Series as the data (one column, named after the Series or "value", after its index).
	void vegaLiteChart(Json spec, imported!"pandaframe.series".Series data, bool useContainerWidth = true)
	{
		vegaLiteChart(spec, seriesFrame(data), useContainerWidth);
	}

	/// ditto, spec as JSON text.
	void vegaLiteChart(string spec, imported!"pandaframe.series".Series data, bool useContainerWidth = true)
	{
		vegaLiteChart(parseJsonString(spec), seriesFrame(data), useContainerWidth);
	}

	/// `st.map` — points on an interactive map (Leaflet). Latitude/longitude columns are detected
	/// automatically (`lat`/`latitude`, `lon`/`lng`/`longitude`) unless named. `size` names a column
	/// with the radius in meters (or use `radius` for all points); `color` is a hex color or a column
	/// with hex colors. Tiles come from OpenStreetMap unless `[map] tileUrl` is configured.
	/// Needs the dub version `StreamlitdMaps` (Leaflet is built in only then).
	void map(DataFrame df, string latitude = null, string longitude = null, string size = null,
		double radius = 0, string color = null, double zoom = -1, int height = 400, bool useContainerWidth = true)
	{
		version (StreamlitdMaps) {} else
		{
			notBuiltIn("map()", "StreamlitdMaps");
			return;
		}
		import streamlitd.errors : StreamlitAPIException;
		import std.algorithm : canFind;
		import std.uni : toLower;
		string pick(string given, string[] names)
		{
			if (given.length)
				return given;
			foreach (c; df.columns)
				if (names.canFind(c.toLower))
					return c;
			return null;
		}
		auto lat = pick(latitude, ["lat", "latitude"]);
		auto lon = pick(longitude, ["lon", "lng", "long", "longitude"]);
		if (lat is null || lon is null)
			throw new StreamlitAPIException("map() needs latitude/longitude columns (e.g. 'lat' and 'lon'); found: "
				~ df.columns.join(", "));
		bool colorCol = color.length && color[0] != '#' && df.columns.canFind(color);
		auto pts = Json.emptyArray;
		foreach (r; recordsJson(df))
		{
			auto la = r[lat], lo = r[lon];
			if (la.type == Json.Type.null_ || lo.type == Json.Type.null_)
				continue;
			auto p = jo("lat", r[lat], "lon", r[lon]);
			if (size.length)
				p["size"] = r[size];
			if (colorCol)
				p["color"] = r[color];
			pts ~= p;
		}
		emit(jo("kind", "map", "points", pts, "radius", radius, "color", colorCol ? null : color, "zoom", zoom,
			"height", height, "fullWidth", useContainerWidth, "tileUrl", sess.mapTileUrl,
			"attribution", sess.mapAttribution));
	}

	// an element whose library the app did not build in (see docs/configuration.md, "Build options")
	private void notBuiltIn(string what, string ver)
	{
		import streamlitd.calendar : logOnce;
		auto msg = what ~ ` is not built into this app: add "versions": ["` ~ ver ~ `"] to its dub.json`;
		logOnce(msg);
		error("`" ~ what ~ "` is not built into this app: add `\"versions\": [\"" ~ ver ~ "\"]` to its dub.json.");
	}

	/// `st.plotly_chart` — renders a Plotly figure (`{"data": [...], "layout": {...}}`, e.g. from
	/// `fig.to_json()` in Python or built in D). `theme: "streamlit"` applies the active design style;
	/// pass `null` for Plotly's own look. With `onSelect: "rerun"` the chart acts as a widget and
	/// returns the current selection (`{"points": [...]}`, or null). Needs the dub version
	/// `StreamlitdPlotly` (Plotly is built in only then).
	Json plotlyChart(Json figure, bool useContainerWidth = true, string theme = "streamlit", int height = 0,
		string key = null, string onSelect = "ignore")
	{
		version (StreamlitdPlotly) {} else
		{
			notBuiltIn("plotlyChart()", "StreamlitdPlotly");
			return onSelect == "rerun" ? Json(null) : Json.undefined;
		}
		auto fig = figure.clone;
		if (fig["data"].type == Json.Type.undefined)
			fig["data"] = Json.emptyArray;
		if (fig["layout"].type != Json.Type.object)
			fig["layout"] = Json.emptyObject;
		auto props = jo("figure", fig, "fullWidth", useContainerWidth, "theme", theme, "height", height,
			"selectable", onSelect == "rerun");
		if (onSelect != "rerun")
		{
			props["kind"] = "plotly";
			emit(props);
			return Json.undefined;
		}
		auto id = widgetId("plotly", key, fig["data"].toString);
		return widget!Json("plotly", id, key, Json(null), (Json v) => v, (Json j) => j, null, props);
	}

	/// ditto, figure as JSON text.
	Json plotlyChart(string figureJson, bool useContainerWidth = true, string theme = "streamlit", int height = 0,
		string key = null, string onSelect = "ignore")
	{
		return plotlyChart(parseJsonString(figureJson), useContainerWidth, theme, height, key, onSelect);
	}
}

unittest
{
	auto df = frame("day", [1, 2, 3], "a.b", [1.0, 2, 3], "c", [3, 2, 1]);
	auto s = buildChartSpec("line", df, "day", null, null, 0, null, null);
	assert(s["transform"][0]["fold"].length == 2);
	assert(s["transform"][0]["fold"][0].get!string == `a\.b`);
	assert(s["encoding"]["x"]["field"].get!string == "day");
	assert(s["data"]["values"].length == 3);
	auto b = buildChartSpec("bar", df, null, ["c"], null, 200, null, null);
	assert(b["encoding"]["x"]["field"].get!string == "(index)");
	assert(b["height"].get!long == 200);
	assert(b["transform"].type == Json.Type.undefined);
	// unstacked bars of several series: side by side (xOffset), stacked ones: none
	auto g = buildChartSpec("bar", df, "day", ["a.b", "c"], null, 0, null, null, false);
	assert(g["encoding"]["xOffset"]["field"].get!string == "series");
	assert("xOffset" !in buildChartSpec("bar", df, "day", ["a.b", "c"], null, 0, null, null, true)["encoding"]);
	// a datetime x within one day: clock labels
	import std.datetime : DateTime;
	auto live = frame("t", [DateTime(2026, 11, 18, 9, 0, 0), DateTime(2026, 11, 18, 9, 0, 5)], "v", [1.0, 2]);
	assert(buildChartSpec("line", live, "t", ["v"], null, 0, null, null)["encoding"]["x"]["axis"]["format"].get!string == "%H:%M:%S");
	auto days_ = frame("t", [DateTime(2026, 11, 18, 9, 0, 0), DateTime(2026, 11, 20, 9, 0, 0)], "v", [1.0, 2]);
	assert("axis" !in buildChartSpec("line", days_, "t", ["v"], null, 0, null, null)["encoding"]["x"]);
	auto h = buildChartSpec("bar", df, "day", ["c"], "a.b", 0, null, null, false, true);
	assert(h["encoding"]["yOffset"]["field"].get!string == `a\.b`);
	// a groupBy result: plotted against its keys
	auto k = buildChartSpec("bar", frame("k", ["a", "b", "a"], "v", [1, 2, 3]).groupBy("k").sum(), null, null, null, 0, null, null);
	assert(k["encoding"]["x"]["field"].get!string == "k" && k["encoding"]["y"]["field"].get!string == "v");
	assert(k["data"]["values"][0]["v"].get!long == 4);
	// a two-level index: the first level on x, the second as colour; with several values: joined labels
	auto two = frame("r", ["N", "N", "S"], "p", ["a", "b", "a"], "v", [1, 2, 3], "w", [4.0, 5, 6]).groupBy(["r", "p"]).sum();
	auto t1 = buildChartSpec("bar", two, null, ["v"], null, 0, null, null);
	assert(t1["encoding"]["x"]["field"].get!string == "r" && t1["encoding"]["color"]["field"].get!string == "p", t1.toString);
	auto t2 = buildChartSpec("bar", two, null, null, null, 0, null, null);
	assert(t2["encoding"]["x"]["field"].get!string == "r / p", t2.toString);
	assert(t2["transform"][0]["fold"].length == 2 && t2["data"]["values"][0]["r / p"].get!string == "N / a", t2.toString);
	// the key kept as a column too: charted against the index, the column is not a series
	auto kept = frame("region", ["N", "S", "N"], "v", [1, 2, 3]).groupBy("region").agg(["region": Agg.count, "v": Agg.sum]);
	auto t3 = buildChartSpec("bar", kept, null, ["v"], null, 0, null, null);
	assert(t3["encoding"]["x"]["field"].get!string == "region (index)", t3.toString);
}
