/// `st.calendarGrid`: rows × days (or weeks) with markers and spans, e.g. a delivery or payment
/// schedule per supplier (streamlitd only).
module streamlitd.calendar;

import std.datetime : Date;
import std.array : join;
import std.conv : to;
import std.math : isNaN;
import vibe.data.json;

/// A row of `st.calendarGrid`. Rows with a `parent` are shown under it, when it is opened.
struct GridRow
{
	string id;
	string label;
	string parent;            /// id of the row this one belongs to (null: a top row)
	string summary;           /// text in the summary column, e.g. "8 / 12 delivered"
	double progress = double.nan;  /// 0..1: a bar in the summary column
	double expected = double.nan;  /// 0..1: a mark on that bar ("expected by today")
}

/// An item on the grid: a marker on one day, or a span from `start` to `end`.
struct GridItem
{
	string id;          /// returned when clicked
	string row;         /// id of its row
	Date start;
	Date end;           /// Date.init: a marker on `start`; else a span (both days included)
	string label;       /// tooltip and accessible name, e.g. "Invoice 42 · 1,200 €"
	double value = double.nan;  /// sizes markers relative to the largest value (NaN: medium)
	string shape;       /// "dot" (default), "square" or "diamond"
	string color;       /// a token ("success", "warning", "error", "info", "muted", "primary"), a hex colour, or null (primary)
	bool outline;       /// hollow marker (e.g. planned rather than done)
}

/// What was clicked in a `st.calendarGrid` (on the run triggered by the click only).
struct GridEvent
{
	string kind;    /// "item", "row" or "cell"; null when nothing was clicked in this run
	string item;    /// the item's id (kind "item")
	string row;     /// the row's id (all kinds)
	Date date;      /// the clicked day (kind "item" and "cell")

	/// Did something get clicked in this run?
	bool opCast(T : bool)() const { return kind.length > 0; }
}

/// The longest range `st.calendarGrid` draws, in days (about ten years).
enum maxGridDays = 3700;

/// Write a warning to stderr, once per message in the process.
package void logOnce(string msg) nothrow
{
	static __gshared bool[string] seen;
	try
	{
		synchronized
		{
			if (msg in seen)
				return;
			if (seen.length > 1000)
				seen = null;
			seen[msg] = true;
		}
		import std.stdio : stderr;
		stderr.writeln("streamlitd: ", msg);
	}
	catch (Exception) {}
}

package Json calendarJson(GridRow[] rows, GridItem[] items, Date start, Date end, string unit, Date today)
{
	import streamlitd.errors : StreamlitAPIException;
	import streamlitd.util : jo;
	if (end < start)
		throw new StreamlitAPIException("calendarGrid(): end is before start");
	if (unit != "day" && unit != "week")
		throw new StreamlitAPIException(`calendarGrid(): unit must be "day" or "week"`);
	// bad data must not break a shared page: a range over ten years (e.g. from a mistyped date in
	// the data) shows the ten years around today, and items that can't be drawn are skipped
	string[] notes;
	if ((end - start).total!"days" > maxGridDays)
	{
		import core.time : days;
		auto c = today < start ? start : today > end ? end : today;
		auto s0 = c - days(maxGridDays / 2);
		auto from = s0 < start ? start : s0;
		auto to = from + days(maxGridDays);
		if (to > end)
		{
			to = end;
			from = end - days(maxGridDays);
		}
		notes ~= "Range shortened to ten years: " ~ from.toISOExtString ~ " – " ~ to.toISOExtString ~ ".";
		start = from;
		end = to;
	}
	size_t skipped;
	bool[string] ids;
	foreach (r; rows)
	{
		if (r.id in ids)
			throw new StreamlitAPIException(`calendarGrid(): duplicate row id "` ~ r.id ~ `"`);
		ids[r.id] = true;
	}
	auto jr = Json.emptyArray;
	foreach (r; rows)
	{
		if (r.parent.length && r.parent !in ids)
			throw new StreamlitAPIException(`calendarGrid(): row "` ~ r.id ~ `" has an unknown parent "` ~ r.parent ~ `"`);
		auto o = jo("id", r.id, "label", r.label, "parent", r.parent, "summary", r.summary);
		if (!isNaN(r.progress)) o["progress"] = r.progress;
		if (!isNaN(r.expected)) o["expected"] = r.expected;
		jr.appendArrayElement(o);
	}
	auto ji = Json.emptyArray;
	foreach (it; items)
	{
		if (it.row !in ids)
			throw new StreamlitAPIException(`calendarGrid(): item "` ~ it.id ~ `" is on an unknown row "` ~ it.row ~ `"`);
		if (it.shape.length && it.shape != "dot" && it.shape != "square" && it.shape != "diamond")
			throw new StreamlitAPIException(`calendarGrid(): shape must be "dot", "square" or "diamond"`);
		auto o = jo("id", it.id, "row", it.row, "start", it.start.toISOExtString, "label", it.label,
			"shape", it.shape.length ? it.shape : "dot", "color", it.color, "outline", it.outline);
		if (it.end != Date.init)
		{
			if (it.end < it.start)
			{
				skipped++;
				continue;
			}
			o["end"] = it.end.toISOExtString;
		}
		if (!isNaN(it.value)) o["value"] = it.value;
		ji.appendArrayElement(o);
	}
	if (skipped)
		notes ~= (skipped == 1 ? "1 item is" : skipped.to!string ~ " items are") ~ " not shown: they end before they start.";
	auto r = jo("rows", jr, "items", ji, "start", start.toISOExtString, "end", end.toISOExtString, "unit", unit,
		"today", today.toISOExtString);
	if (notes.length)
	{
		r["note"] = notes.join(" ");
		logOnce("calendarGrid(): " ~ r["note"].get!string);
	}
	return r;
}

/// Decode a click event from the browser; unknown items, rows or dates make it empty.
package GridEvent decodeGridEvent(Json j, GridRow[] rows, GridItem[] items, Date start, Date end)
{
	GridEvent e;
	if (j.type != Json.Type.object)
		return e;
	auto kind = j["kind"].opt!string(null);
	auto row = j["row"].opt!string(null);
	bool rowOk;
	foreach (r; rows)
		rowOk = rowOk || r.id == row;
	if (!rowOk)
		return e;
	Date d;
	if (j["date"].type == Json.Type.string)
	{
		try
			d = Date.fromISOExtString(j["date"].get!string);
		catch (Exception)
			return e;
		if (d < start || d > end)
			return e;
	}
	switch (kind)
	{
		case "item":
			auto id = j["item"].opt!string(null);
			foreach (it; items)
				if (it.id == id && it.row == row)
					return GridEvent("item", id, row, d == Date.init ? it.start : d);
			return e;
		case "row":
			return GridEvent("row", null, row, Date.init);
		case "cell":
			if (d == Date.init)
				return e;
			return GridEvent("cell", null, row, d);
		default:
			return e;
	}
}

/// `st.calendarGrid`, mixed into `St`.
mixin template CalendarElements()
{
	/// A calendar grid (streamlitd only): one row per `GridRow` (rows with a `parent` open under
	/// it), one column per day (or week) from `start` to `end`, with markers and spans. Weekends,
	/// today and month starts are marked. Clicking an item, a row name or an empty day reruns the
	/// app and returns a `GridEvent` (like a button: only in that run). `focus` scrolls to an
	/// item and highlights it once. Keyboard: arrows move between items, Enter opens.
	/// ---
	/// auto ev = st.calendarGrid(rows, items, Date(2026, 11, 1), Date(2026, 12, 31), key: "plan");
	/// if (ev.kind == "item") st.dialog("Delivery", (St d) { d.write(ev.item); });
	/// ---
	GridEvent calendarGrid(GridRow[] rows, GridItem[] items, Date start, Date end, string unit = "day",
		string key = null, string focus = null, int height = 0, Date today = Date.init, string summaryLabel = null,
		int expanded = 0)
	{
		import std.datetime : Clock;
		import streamlitd.calendar : calendarJson, decodeGridEvent;
		if (today == Date.init)
			today = cast(Date) Clock.currTime();
		auto p = calendarJson(rows, items, start, end, unit, today);
		end = Date.fromISOExtString(p["end"].get!string); // shortened when over ten years
		start = Date.fromISOExtString(p["start"].get!string);
		p["focus"] = focus;
		p["height"] = height;
		p["summaryLabel"] = summaryLabel;
		p["expanded"] = expanded;
		auto id = widgetId("calendar_grid", key, start.toISOExtString, end.toISOExtString, unit);
		p["memoKey"] = id;
		return widget!GridEvent("calendar_grid", id, key, GridEvent.init, (GridEvent v) => Json(null),
			(Json j) => decodeGridEvent(j, rows, items, start, end), null, p, true);
	}
}

unittest
{
	auto rows = [GridRow("acme", "ACME"), GridRow("rocket", "Rocket", "acme")];
	auto items = [GridItem("i1", "rocket", Date(2026, 1, 5), Date.init, "Invoice", 100)];
	auto j = calendarJson(rows, items, Date(2026, 1, 1), Date(2026, 1, 31), "day", Date(2026, 1, 10));
	assert(j["rows"][1]["parent"].get!string == "acme" && j["items"][0]["start"].get!string == "2026-01-05");
	import std.exception : assertThrown;
	assertThrown(calendarJson([GridRow("a", "A", "nope")], null, Date(2026, 1, 1), Date(2026, 1, 2), "day", Date.init));
	assertThrown(calendarJson(rows, [GridItem("x", "zz", Date(2026, 1, 1))], Date(2026, 1, 1), Date(2026, 1, 2), "day", Date.init));
	assertThrown(calendarJson(rows, null, Date(2026, 1, 2), Date(2026, 1, 1), "day", Date.init));
	// bad data: a range over ten years shows the years around today; items ending before they start are skipped
	auto bad = items ~ GridItem("i2", "rocket", Date(2026, 1, 9), Date(2026, 1, 3));
	auto k = calendarJson(rows, bad, Date(2020, 1, 1), Date(9999, 12, 31), "day", Date(2026, 1, 10));
	assert(k["start"].get!string == "2020-12-17" && k["end"].get!string == "2031-02-03", k.toString);
	import std.algorithm : canFind;
	assert(k["items"].length == 1 && k["note"].get!string.canFind("1 item is not shown"), k["note"].toString);
	auto early = calendarJson(rows, null, Date(1, 1, 1), Date(2026, 3, 1), "day", Date(2026, 1, 10));
	assert(early["end"].get!string == "2026-03-01" && early["note"].type == Json.Type.string);
	assert(j["note"].type == Json.Type.undefined);
	auto ev = decodeGridEvent(parseJsonString(`{"kind": "item", "item": "i1", "row": "rocket"}`), rows, items,
		Date(2026, 1, 1), Date(2026, 1, 31));
	assert(ev.kind == "item" && ev.date == Date(2026, 1, 5) && cast(bool) ev);
	assert(!decodeGridEvent(parseJsonString(`{"kind": "item", "item": "i1", "row": "acme"}`), rows, items,
		Date(2026, 1, 1), Date(2026, 1, 31)));
	auto cell = decodeGridEvent(parseJsonString(`{"kind": "cell", "row": "acme", "date": "2026-01-20"}`), rows, items,
		Date(2026, 1, 1), Date(2026, 1, 31));
	assert(cell.kind == "cell" && cell.date == Date(2026, 1, 20));
	assert(!decodeGridEvent(parseJsonString(`{"kind": "cell", "row": "acme", "date": "2027-01-20"}`), rows, items,
		Date(2026, 1, 1), Date(2026, 1, 31)));
}
