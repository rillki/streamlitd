/// The bridge between pandaframe frames and the JSON the browser gets: the table payload, chart records,
/// frames built from JSON rows, one cell as JSON, and CSV text for downloads.
///
/// streamlitd's tables and charts take a pandaframe `DataFrame` (`import streamlitd;` also imports
/// `pandaframe`). The functions here are what only streamlitd needs on top of it.
module streamlitd.dataframe;

import std.algorithm : canFind, sort;
import std.array : appender;
import std.conv : to;
import std.exception : enforce;
import vibe.data.json;

import pandaframe.column : Column;
import pandaframe.dtype : DType, DateTime64;
import std.datetime.date : Date;
import pandaframe.frame : DataFrame, ColumnKind, columnKind;
import pandaframe.scalar : Scalar;
import pandaframe.io.json : toTableJson;

/// Whether the frame's row labels are data worth showing: a named index (the keys of a `groupBy(...).sum()`,
/// a `setIndex("day")`), a MultiIndex, or labels that are not integers. Tables and charts show such an index as
/// their first column(s). The unnamed integer labels that filtering and sorting leave are not shown: the tables
/// number their rows themselves.
bool hasLabels(DataFrame df)
{
	auto ix = df.index;
	return ix.isMulti || ix.name.length > 0 || (!ix.isRange && ix.dtype != DType.int64);
}

/// The frame as tables and charts show it: when its index holds data (`hasLabels`), the index levels become the
/// first columns. Each gets the level's name, or "index" ("level_0", "level_1", ... for a MultiIndex); a name a
/// column already has gets " (index)" added ("id (index)", then "id (index 2)", ...), so a frame that keeps its
/// key both as index and as column (`setIndex("id", drop: false)`) still shows.
DataFrame shownFrame(DataFrame df)
{
	if (!hasLabels(df))
		return df;
	auto ix = df.index;
	immutable levels = ix.isMulti ? ix.nlevels : 1;
	bool[string] taken;
	foreach (c; df.columns)
		taken[c] = true;
	string[] names;
	foreach (k; 0 .. levels)
	{
		string base = ix.isMulti ? ix.names[k] : ix.name;
		if (!base.length)
			base = levels == 1 ? "index" : "level_" ~ k.to!string;
		string n = base;
		for (int i = 1; n in taken; i++)
			n = base ~ (i == 1 ? " (index)" : " (index " ~ i.to!string ~ ")");
		taken[n] = true;
		names ~= n;
	}
	return (levels == 1 ? df.renameAxis(names[0]) : df.renameAxis(names)).resetIndex();
}

/// The values of column `col` as JSON, encoded as in `tableJson`. Numbers, text and booleans are converted
/// directly; dates, datetimes, durations, categories and other values take pandaframe's table encoding.
Json[] columnJson(DataFrame df, string col)
{
	import std.math : isFinite;
	import pandaframe.dtype : NumWidth;

	auto c = df.column(col);
	auto r = new Json[c.length];
	if (!c.isCategorical)
		switch (c.dtype)
		{
			case DType.int64:
				auto a = c.array!long;
				if (c.width == NumWidth.uint64) // the unsigned value's digits (a JSON number may be that large)
					foreach (i, v; a)
						r[i] = c.isNull(i) ? Json(null) : parseJsonString((cast(ulong) v).to!string);
				else
					foreach (i, v; a)
						r[i] = c.isNull(i) ? Json(null) : Json(v);
				return r;
			case DType.float64:
				foreach (i, v; c.array!double)
					r[i] = c.isNull(i) || !isFinite(v) ? Json(null) : Json(v);
				return r;
			case DType.bool_:
				foreach (i, v; c.array!bool)
					r[i] = c.isNull(i) ? Json(null) : Json(v);
				return r;
			case DType.string_:
				foreach (i, v; c.array!string)
					r[i] = c.isNull(i) ? Json(null) : Json(v);
				return r;
			case DType.date:
				foreach (i, v; c.array!Date)
					r[i] = c.isNull(i) ? Json(null) : Json(v.toISOExtString);
				return r;
			case DType.datetime:
				if (c.tz !is null)
					break; // aware: local time and offset, as pandaframe writes them
				foreach (i, v; c.array!DateTime64)
					r[i] = c.isNull(i) ? Json(null) : Json(isoDateTime(v));
				return r;
			default:
				break;
		}
	auto t = parseJsonString(new DataFrame([col], [c]).toTableJson());
	foreach (size_t i, row; t["data"])
		r[i] = row[0];
	return r;
}

// a naive datetime as the table JSON writes it: ISO 8601, the fraction without trailing zeros
private string isoDateTime(DateTime64 t)
{
	import std.string : indexOf, stripRight;

	string s = t.toString;
	s = s.length > 10 ? s[0 .. 10] ~ "T" ~ s[11 .. $] : s ~ "T00:00:00";
	if (s.indexOf('.') >= 0)
	{
		s = s.stripRight("0");
		if (s[$ - 1] == '.')
			s = s[0 .. $ - 1];
	}
	return s;
}

/// The table payload: `{"columns": [{"name", "type"}], "data": [[...row...]]}`, of the frame as `shownFrame`
/// gives it. `type` is the column's `ColumnKind`; dates are `2024-01-02`, datetimes ISO 8601, missing values
/// and NaN `null`. The same as `parseJsonString(toTableJson(...))`, without writing and parsing the text.
Json tableJson(DataFrame df)
{
	auto d = shownFrame(df);
	auto names = d.columns;
	auto cols = new Json[names.length];
	auto vals = new Json[][names.length];
	foreach (k, n; names)
	{
		cols[k] = Json(["name": Json(n), "type": Json(columnKind(d.column(n)).to!string)]);
		vals[k] = columnJson(d, n);
	}
	auto data = new Json[d.length];
	foreach (i; 0 .. d.length)
	{
		auto row = new Json[names.length];
		foreach (k; 0 .. names.length)
			row[k] = vals[k][i];
		data[i] = Json(row);
	}
	return Json(["columns": Json(cols), "data": Json(data)]);
}

/// The rows as `[{column: value}]` records (Vega-Lite's `data.values`), of the frame as `shownFrame` gives it,
/// with the values encoded as in `tableJson`.
Json recordsJson(DataFrame df)
{
	auto d = shownFrame(df);
	auto names = d.columns;
	auto vals = new Json[][names.length];
	foreach (k, n; names)
		vals[k] = columnJson(d, n);
	auto a = new Json[d.length];
	foreach (i; 0 .. d.length)
	{
		Json[string] o;
		foreach (k, n; names)
			o[n] = vals[k][i];
		a[i] = Json(o);
	}
	return Json(a);
}

/// The kind of column `col` (throws `KeyError` when there is no such column).
ColumnKind columnKindOf(DataFrame df, string col)
{
	return columnKind(df.column(col));
}

/// The kind of JSON values: `integer`, `number` (integers mixed with floats), `boolean` or `text` when all
/// present values agree, `object` otherwise; `text` when no value is present.
ColumnKind inferKind(Json[] values)
{
	ColumnKind k = ColumnKind.text;
	bool first = true;
	foreach (v; values)
	{
		ColumnKind vk;
		switch (v.type)
		{
			case Json.Type.null_: case Json.Type.undefined: continue;
			case Json.Type.int_: case Json.Type.bigInt: vk = ColumnKind.integer; break;
			case Json.Type.float_: vk = ColumnKind.number; break;
			case Json.Type.bool_: vk = ColumnKind.boolean; break;
			case Json.Type.string: vk = ColumnKind.text; break;
			default: return ColumnKind.object;
		}
		if (first)
		{
			k = vk;
			first = false;
		}
		else if (k != vk)
		{
			if ((k == ColumnKind.integer && vk == ColumnKind.number) || (k == ColumnKind.number && vk == ColumnKind.integer))
				k = ColumnKind.number;
			else
				return ColumnKind.object;
		}
	}
	return k;
}

private DType dtypeOfKind(ColumnKind k)
{
	final switch (k)
	{
		case ColumnKind.integer: return DType.int64;
		case ColumnKind.number: return DType.float64;
		case ColumnKind.text: return DType.string_;
		case ColumnKind.boolean: return DType.bool_;
		case ColumnKind.date: return DType.date;
		case ColumnKind.datetime: return DType.datetime;
		case ColumnKind.object: return DType.object_;
	}
}

/// `v` as a value of a column of kind `k`: text is parsed for numbers, booleans, dates and datetimes, numbers
/// are converted between integer and float (a fractional number in an integer column is missing), empty text
/// is missing outside text columns. A value that does not convert is missing; `object` columns keep the JSON's
/// own value.
Scalar scalarFor(Json v, ColumnKind k)
{
	import std.datetime.date : Date;
	import std.string : strip;

	immutable dt = dtypeOfKind(k);
	if (v.type == Json.Type.null_ || v.type == Json.Type.undefined)
		return Scalar.na(dt);
	try
	{
		final switch (k)
		{
			case ColumnKind.integer:
				if (v.type == Json.Type.int_ || v.type == Json.Type.bigInt) return Scalar(v.get!long);
				if (v.type == Json.Type.bool_) return Scalar(v.get!bool ? 1L : 0L);
				if (v.type == Json.Type.float_)
				{
					const d = v.get!double;
					return d == cast(long) d ? Scalar(cast(long) d) : Scalar.na(dt);
				}
				if (v.type == Json.Type.string)
				{
					auto s = v.get!string.strip;
					if (!s.length) return Scalar.na(dt);
					try return Scalar(s.to!long);
					catch (Exception)
					{
						const d = s.to!double;
						return d == cast(long) d ? Scalar(cast(long) d) : Scalar.na(dt);
					}
				}
				return Scalar.na(dt);
			case ColumnKind.number:
				if (v.type == Json.Type.int_ || v.type == Json.Type.bigInt) return Scalar(cast(double) v.get!long);
				if (v.type == Json.Type.float_) return Scalar(v.get!double);
				if (v.type == Json.Type.bool_) return Scalar(v.get!bool ? 1.0 : 0.0);
				if (v.type == Json.Type.string)
				{
					auto s = v.get!string.strip;
					return s.length ? Scalar(s.to!double) : Scalar.na(dt);
				}
				return Scalar.na(dt);
			case ColumnKind.boolean:
				if (v.type == Json.Type.bool_) return Scalar(v.get!bool);
				if (v.type == Json.Type.int_) return Scalar(v.get!long != 0);
				if (v.type == Json.Type.string)
				{
					auto s = v.get!string.strip;
					if (!s.length) return Scalar.na(dt);
					return Scalar(s == "true" || s == "True" || s == "1");
				}
				return Scalar.na(dt);
			case ColumnKind.text:
				return Scalar(v.type == Json.Type.string ? v.get!string : v.toString);
			case ColumnKind.date:
			{
				if (v.type != Json.Type.string) return Scalar.na(dt);
				auto s = v.get!string.strip;
				return s.length ? Scalar(Date.fromISOExtString(s[0 .. s.length < 10 ? $ : 10])) : Scalar.na(dt);
			}
			case ColumnKind.datetime:
			{
				if (v.type != Json.Type.string) return Scalar.na(dt);
				auto s = v.get!string.strip;
				return s.length ? Scalar(DateTime64.parse(s)) : Scalar.na(dt);
			}
			case ColumnKind.object:
				switch (v.type)
				{
					case Json.Type.int_: case Json.Type.bigInt: return Scalar(v.get!long);
					case Json.Type.float_: return Scalar(v.get!double);
					case Json.Type.bool_: return Scalar(v.get!bool);
					case Json.Type.string: return Scalar(v.get!string);
					default: return Scalar(v.toString);
				}
		}
	}
	catch (Exception)
		return Scalar.na(dt);
}

/// A column of kind `k` holding `values` (converted by `scalarFor`).
Column columnOf(Json[] values, ColumnKind k)
{
	auto s = new Scalar[values.length];
	foreach (i, v; values)
		s[i] = scalarFor(v, k);
	return Column.fromScalars(s, dtypeOfKind(k));
}

/// A frame from rows of JSON values, one per column of `names`. Each column's kind is inferred from its
/// values (`inferKind`); `null` is a missing value.
DataFrame frameFromJsonRows(string[] names, Json[][] rows)
{
	auto cols = new Json[][](names.length);
	foreach (r; rows)
	{
		enforce(r.length == names.length, "row length does not match column count");
		foreach (i, v; r)
			cols[i] ~= v;
	}
	Column[] cs;
	foreach (c; cols)
		cs ~= columnOf(c, inferKind(c));
	return new DataFrame(names.dup, cs);
}

/// A frame from a JSON array of objects (records). JSON objects do not keep key order: `order` fixes the
/// order of the columns it names, the others follow sorted by name.
DataFrame frameFromRecords(Json records, string[] order = null)
{
	string[] names = order.dup;
	bool[string] seen;
	foreach (n; names)
		seen[n] = true;
	string[] extra;
	if (records.type == Json.Type.array)
		foreach (rec; records)
			if (rec.type == Json.Type.object)
				foreach (string k, v; rec)
					if (k !in seen)
					{
						seen[k] = true;
						extra ~= k;
					}
	extra.sort();
	names ~= extra;
	Json[][] rows;
	if (records.type == Json.Type.array)
		foreach (rec; records)
		{
			Json[] r;
			foreach (n; names)
			{
				auto v = rec.type == Json.Type.object ? rec[n] : Json.undefined;
				r ~= v.type == Json.Type.undefined ? Json(null) : v;
			}
			rows ~= r;
		}
	return frameFromJsonRows(names, rows);
}

/// A value as JSON, encoded as in `tableJson`.
Json scalarJson(Scalar v)
{
	import std.math : isFinite;

	if (v.isNull)
		return Json(null);
	switch (v.dtype)
	{
		case DType.int64: return v.isUnsigned ? parseJsonString(v.toString) : Json(v.get!long); // as tableJson writes it
		case DType.float64: return isFinite(v.get!double) ? Json(v.get!double) : Json(null);
		case DType.bool_: return Json(v.get!bool);
		case DType.string_: return Json(v.get!string);
		default:
			// dates, datetimes (with their zone), durations, objects: the table JSON's encoding
			auto t = parseJsonString(new DataFrame(["v"], [Column.fromScalars([v])]).toTableJson());
			return t["data"][0][0];
	}
}

/// Cell (`row`, `col`) as JSON, encoded as in `tableJson`.
Json cellJson(DataFrame df, size_t row, string col)
{
	return scalarJson(df.column(col)[row]);
}

/// The frame with cells set from JSON (`cells[row][column]`), each converted to its column's kind
/// (`scalarFor`). The source frame is not changed; the column dtypes and the index stay.
DataFrame withCells(DataFrame df, Json[string][size_t] cells)
{
	if (!cells.length)
		return df;
	auto names = df.columns;
	Column[] cols;
	foreach (n; names)
	{
		auto c = df.column(n);
		bool touched;
		foreach (r, row; cells)
			if (n in row)
				touched = true;
		if (!touched)
		{
			cols ~= c;
			continue;
		}
		const k = columnKind(c);
		auto vals = new Scalar[c.length];
		foreach (i; 0 .. c.length)
			vals[i] = c[i];
		foreach (r, row; cells)
			if (auto v = n in row)
				if (r < vals.length)
					vals[r] = scalarFor(*v, k);
		cols ~= Column.fromScalars(vals, c.isCategorical ? dtypeOfKind(k) : c.dtype);
	}
	return new DataFrame(names, cols, df.index);
}

/// The frame with rows of JSON values appended (one value per column, converted to the column's kind). The
/// result has a fresh `0 .. n-1` index.
DataFrame withJsonRows(DataFrame df, Json[][] rows)
{
	auto names = df.columns;
	Column[] cols;
	foreach (j, n; names)
	{
		auto c = df.column(n);
		const k = columnKind(c);
		auto vals = new Scalar[c.length + rows.length];
		foreach (i; 0 .. c.length)
			vals[i] = c[i];
		foreach (i, r; rows)
		{
			enforce(r.length == names.length, "row length does not match column count");
			vals[c.length + i] = scalarFor(r[j], k);
		}
		cols ~= Column.fromScalars(vals, c.isCategorical ? dtypeOfKind(k) : c.dtype);
	}
	return new DataFrame(names, cols);
}

/// CSV text without the index: a header line, then one line per row, quoted where needed.
///
/// `safe`: text cells that a spreadsheet would run as a formula (starting with `=`, `+`, `-`, `@`, Tab or
/// CR, and not a number) get a leading `'`. Use it for files people open in Excel when the data holds
/// text users typed ("CSV injection"). The tables' built-in "CSV" download button applies the same rule
/// (`csvSafe` in table.js).
string csvText(DataFrame df, char separator = ',', bool safe = false)
{
	import std.array : replace;

	static bool number(string t)
	{
		try
		{
			t.to!double;
			return true;
		}
		catch (Exception)
			return false;
	}

	string esc(string s)
	{
		if (safe && s.length && (s[0] == '=' || s[0] == '+' || s[0] == '-' || s[0] == '@' || s[0] == '\t'
			|| s[0] == '\r') && !number(s))
			s = "'" ~ s;
		if (s.canFind(separator) || s.canFind('"') || s.canFind('\n') || s.canFind('\r'))
			return `"` ~ s.replace(`"`, `""`) ~ `"`;
		return s;
	}

	static string text(Json v)
	{
		switch (v.type)
		{
			case Json.Type.null_: case Json.Type.undefined: return "";
			case Json.Type.string: return v.get!string;
			default: return v.toString;
		}
	}

	auto names = df.columns;
	auto vals = new Json[][names.length];
	foreach (k, n; names)
		vals[k] = columnJson(df, n);
	auto o = appender!string;
	foreach (k, n; names)
	{
		if (k)
			o ~= separator;
		o ~= esc(n);
	}
	o ~= '\n';
	foreach (r; 0 .. df.length)
	{
		foreach (k; 0 .. names.length)
		{
			if (k)
				o ~= separator;
			o ~= esc(text(vals[k][r]));
		}
		o ~= '\n';
	}
	return o.data;
}

unittest
{
	import pandaframe : frame, readCsv, Text;
	import std.algorithm : startsWith;

	// the payload matches what the browser has always got
	auto df = frame("name", ["ann", "bob"], "age", [31, 25], "score", [1.5, double.nan], "ok", [true, false]);
	assert(tableJson(df) == parseJsonString(`{"columns":[{"name":"name","type":"text"},{"name":"age","type":"integer"},`
		~ `{"name":"score","type":"number"},{"name":"ok","type":"boolean"}],"data":[["ann",31,1.5,true],["bob",25,null,false]]}`),
		tableJson(df).toString);
	assert(recordsJson(df)[1]["score"].type == Json.Type.null_);
	assert(recordsJson(df)[0]["age"].get!long == 31);
	assert(columnKindOf(df, "score") == ColumnKind.number);

	// dates and a labelled index
	auto c = readCsv(Text("day,v\n2024-01-02,1\n2024-02-03,2\n"), parseDates: ["day"]);
	assert(cellJson(c, 1, "day") == tableJson(c)["data"][1][0]);
	auto g = frame("k", ["a", "b", "a"], "v", [1, 2, 3]).groupBy("k").sum();
	assert(hasLabels(g) && !hasLabels(df) && !hasLabels(df[df["age"].gt(26)]));
	assert(tableJson(g)["columns"][0]["name"].get!string == "k");
	assert(tableJson(g)["data"][0].toString == `["a",4]`);

	// frames from JSON
	auto o = frameFromRecords(parseJsonString(`[{"z":1,"a":2,"m":3}]`), ["m"]);
	assert(o.columns == ["m", "a", "z"]);
	auto j = frameFromRecords(parseJsonString(`[{"a":1,"b":"x"},{"a":2.5}]`));
	assert(columnKindOf(j, "a") == ColumnKind.number);
	assert(cellJson(j, 1, "b").type == Json.Type.null_);
	auto r = frameFromJsonRows(["i", "t"], [[Json(1), Json("x")], [Json(null), Json("y")]]);
	assert(columnKindOf(r, "i") == ColumnKind.integer);
	assert(tableJson(r)["data"].toString == `[[1,"x"],[null,"y"]]`);

	// cells and rows from the browser, converted to the column's kind
	Json[string][size_t] edits;
	edits[1] = ["age": Json("20"), "name": Json("Bob")];
	auto e = withCells(df, edits);
	assert(e["age"].toArray!long == [31, 20] && e["name"].toArray!string == ["ann", "Bob"]);
	assert(df["age"].toArray!long == [31, 25]); // the source is unchanged
	auto a = withJsonRows(df, [[Json("cy"), Json(7), Json("2.5"), Json(null)]]);
	assert(a.length == 3 && cellJson(a, 2, "score").get!double == 2.5 && cellJson(a, 2, "ok").type == Json.Type.null_);

	// CSV: formulas are defused with `safe`, numbers stay numbers
	auto f = frame("v", ["=HYPERLINK(\"x\")", "-5", "+cmd", "@SUM(A1)", "ok", "-1.5e3"]);
	assert(csvText(f, ',', true) == "v\n\"'=HYPERLINK(\"\"x\"\")\"\n-5\n'+cmd\n'@SUM(A1)\nok\n-1.5e3\n", csvText(f, ',', true));
	assert(csvText(f).canFind("\n+cmd\n"));
	assert(csvText(df).startsWith("name,age,score,ok\nann,31,1.5,true\nbob,25,,false\n"), csvText(df));
}

unittest
{
	import pandaframe;
	import std.datetime : DateTime, Date;
	import std.typecons : Nullable;

	// the payload built from the columns equals pandaframe's table JSON, for every kind of column
	auto df = frame("i", [1, 2, 3], "f", [1.5, double.nan, double.infinity], "s", ["a", "", "c"],
		"b", [true, false, true], "d", [Date(2024, 1, 2), Date(2024, 2, 3), Date(2024, 3, 4)],
		"t", [DateTime(2024, 1, 2, 9, 0, 0), DateTime(2024, 1, 2, 9, 30, 0), DateTime(2024, 1, 3, 0, 0, 0)]);
	df["u"] = new Series(Column.fromScalars([Scalar(ulong.max), Scalar(1UL), Scalar(2UL)]));
	df["c"] = df["s"].astype("category");
	df["n"] = series([Nullable!long(1), Nullable!long.init, Nullable!long(3)]);
	df["tz"] = df["t"].dt.tzLocalize("Asia/Almaty");
	df["ms"] = series([DateTime64.parse("2024-01-02 09:00:00.250"), DateTime64.parse("2024-01-02 00:00:00"),
		DateTime64.parse("2024-01-02 09:00:00.000001")]);
	df["dn"] = series([Nullable!Date(Date(2024, 1, 2)), Nullable!Date.init, Nullable!Date(Date(1, 1, 1))]);
	auto signed = df.drop(columns: ["u"]); // pandaframe's table JSON writes a uint64 value as signed
	assert(tableJson(signed) == parseJsonString(signed.toTableJson()), tableJson(signed).toString ~ "\n" ~ signed.toTableJson());
	assert(tableJson(df)["data"][0][6].toString == "18446744073709551615", tableJson(df)["data"][0].toString);
	assert(csvText(df[["u"]]) == "u\n18446744073709551615\n1\n2\n", csvText(df[["u"]]));
	auto g = df.groupBy("s").sum(numericOnly: true);
	assert(tableJson(g) == parseJsonString(g.toTableJson(index: true)), tableJson(g).toString);
	foreach (n; df.columns)
		foreach (i; 0 .. df.length)
			assert(columnJson(df, n)[i] == cellJson(df, i, n), n);
	assert(recordsJson(df)[0]["u"] == tableJson(df)["data"][0][6]);

	// an index named like a column is shown under another name instead of failing
	auto k = frame("id", ["a", "b"], "v", [1, 2]).setIndex("id", drop: false);
	assert(shownFrame(k).columns == ["id (index)", "id", "v"], shownFrame(k).columns.to!string);
	auto agg = frame("region", ["N", "S", "N"], "v", [1, 2, 3]).groupBy("region").agg(["region": Agg.count, "v": Agg.sum]);
	assert(shownFrame(agg).columns == ["region (index)", "region", "v"], shownFrame(agg).columns.to!string);
	auto un = frame("index", [5, 6], "x", ["a", "b"]).setIndex("x").renameAxis(cast(string) null);
	assert(shownFrame(un).columns == ["index (index)", "index"], shownFrame(un).columns.to!string);
	auto twice = frame("k", [1, 2], "k (index)", [3, 4], "v", ["a", "b"]).setIndex("v").renameAxis("k");
	assert(shownFrame(twice).columns == ["k (index 2)", "k", "k (index)"], shownFrame(twice).columns.to!string);
	auto multi = frame("a", ["x", "y"], "b", [1, 2], "v", [3.0, 4]).setIndex(["a", "b"]);
	multi["a"] = [7, 8];
	assert(shownFrame(multi).columns == ["a (index)", "b", "v", "a"], shownFrame(multi).columns.to!string);
	assert(tableJson(multi)["columns"].length == 4);
	assert(!hasLabels(shownFrame(k)) && shownFrame(frame("v", [1])).columns == ["v"]);
}
