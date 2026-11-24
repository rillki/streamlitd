/// SVG icons: `":material/home:"` anywhere an element takes an `icon` (see docs/icons.md).
///
/// A built-in set of Material Symbols (`coreIconNames`) is always compiled in. Any other
/// Material Symbol, or an icon of your own (`views/icons/<set>/<name>.svg` on the app's string
/// import paths), is compiled in where the app writes `icon!":material/rocket_launch:"`: only the
/// icons an app uses end up in its binary, and a misspelt name fails the build.
module streamlitd.icons;

/// The Material Symbols every app has without `icon!` (the icons streamlitd's own UI uses, and
/// common app icons). Other names need `icon!":material/<name>:"` or `bundleIcons!`.
enum string[] coreIconNames = [
	// streamlitd's own UI
	"check_circle", "info", "warning", "error", "content_copy", "inbox", "refresh", "settings",
	"logout", "login", "menu", "close", "more_vert", "lock", "progress_activity", "thumb_up", "thumb_down",
	"sentiment_very_dissatisfied", "sentiment_dissatisfied", "sentiment_neutral", "sentiment_satisfied",
	"sentiment_very_satisfied", "send", "schedule", "person", "smart_toy",
	// navigation and pages
	"home", "dashboard", "apps", "list", "table", "view_kanban", "timeline", "calendar_month",
	"event", "map", "folder", "description", "article", "analytics", "bar_chart",
	"monitoring", "query_stats", "trending_up", "trending_down", "admin_panel_settings", "tune",
	"help", "support_agent", "chat", "mail", "notifications", "group", "person_add",
	"account_circle", "badge", "work", "task_alt", "flag", "label", "bookmark", "star", "favorite",
	// actions
	"add", "edit", "delete", "save", "search", "filter_list", "download", "upload",
	"share", "link", "open_in_new", "attach_file", "visibility", "check", "cancel", "sync",
	"arrow_forward", "arrow_back", "play_arrow", "pause", "stop",
	// things
	"shopping_cart", "payments", "receipt_long", "account_balance", "inventory_2",
	"local_shipping", "public", "cloud", "database", "code", "terminal", "build", "science",
	"school", "lightbulb", "bolt", "rocket_launch", "speed", "security", "key", "palette",
];

/// `icon!":set/name:"`: compiles the icon into the app and returns the same string, so it fits
/// any `icon` parameter: `Page(&launch, "Launch", icon!":material/rocket_launch:")`.
/// `material` icons come with streamlitd; any other set is read from `icons/<set>/<name>.svg`
/// on the app's string import paths (e.g. `"stringImportPaths": ["views"]` and
/// `views/icons/acme/logo.svg` for `icon!":acme/logo:"`).
template icon(string spec)
{
	private enum parts = splitIconName(spec);
	static assert(parts.length == 2, "icon!\"" ~ spec ~ "\": write \":set/name:\", e.g. icon!\":material/home:\"");
	static if (parts[0] == "material")
	{
		private enum d = findMaterialPath(import(materialBucket(parts[1])), parts[1]);
		static assert(d.length, "icon!\"" ~ spec ~ "\": there is no Material Symbol \"" ~ parts[1] ~
			"\" (names: https://fonts.google.com/icons)");
		private enum svg = materialSvg(d);
	}
	else
	{
		private enum svg = import("icons/" ~ parts[0] ~ "/" ~ parts[1] ~ ".svg");
		static assert(svgProblem(svg) is null, "icon!\"" ~ spec ~ "\": " ~ svgProblem(svg));
	}
	shared static this() { putIcon(parts[0] ~ "/" ~ parts[1], svg); }
	enum icon = spec;
}

/// Compiles several icons in, e.g. names the app builds at run time or Streamlit code ported as
/// plain strings: `static immutable myIcons = bundleIcons!(":material/rocket:", ":acme/logo:");`.
/// Returns the names.
enum string[] bundleIcons(specs...) = () {
	string[] r;
	static foreach (s; specs)
		r ~= icon!s;
	return r;
}();

/// Add an icon at run time (e.g. SVG text from a file or a database): `registerIcon("acme/logo", svg)`
/// makes `":acme/logo:"` available. Throws if the name or the SVG is not acceptable (an `<svg>`
/// root; no scripts, event handlers or external references).
void registerIcon(string setSlashName, string svg)
{
	import std.exception : enforce;
	auto parts = splitIconName(":" ~ setSlashName ~ ":");
	enforce(parts.length == 2, "registerIcon(): the name must be \"set/name\" (lowercase letters, digits, _ and -), not \"" ~
		setSlashName ~ "\"");
	auto p = svgProblem(svg);
	enforce(p is null, "registerIcon(\"" ~ setSlashName ~ "\"): " ~ p);
	putIcon(setSlashName, svg);
}

/// True if `":set/name:"` (or `"set/name"`) is available in this app.
bool hasIcon(string name)
{
	if (name.length > 2 && name[0] == ':' && name[$ - 1] == ':')
		name = name[1 .. $ - 1];
	synchronized (lock)
		return (name in g_icons) !is null;
}

// ---------------------------------------------------------------- implementation

private __gshared string[string] g_icons; // "material/home" -> SVG text
private __gshared Object lock;

shared static this()
{
	lock = new Object;
	// enum: looked up at compile time, so only the icons (not their whole bucket files) are embedded
	static foreach (n; coreIconNames)
	{{
		enum svg = materialSvg(findMaterialPath(import(materialBucket(n)), n));
		static assert(svg.length > 120, "no Material Symbol " ~ n);
		putIcon("material/" ~ n, svg);
	}}
}

package void putIcon(string key, string svg) nothrow
{
	try
	{
		if (lock is null) // icon! constructors may run before this module's
			lock = new Object;
		synchronized (lock)
			g_icons[key] = svg;
	}
	catch (Exception) {}
}

/// The SVG text of `set/name`, or null.
package string iconSvg(string key)
{
	synchronized (lock)
		if (auto p = key in g_icons)
			return *p;
	return null;
}

/// `":set/name:"` -> ["set", "name"]; anything else -> [].
package string[] splitIconName(string s) pure nothrow @safe
{
	if (s.length < 5 || s[0] != ':' || s[$ - 1] != ':')
		return null;
	s = s[1 .. $ - 1];
	size_t slash = size_t.max;
	foreach (i, c; s)
	{
		if (c == '/')
		{
			if (slash != size_t.max)
				return null;
			slash = i;
		}
		else if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' || c == '-'))
			return null;
	}
	if (slash == size_t.max || slash == 0 || slash == s.length - 1 || !(s[0] >= 'a' && s[0] <= 'z'))
		return null;
	return [s[0 .. slash], s[slash + 1 .. $]];
}

// Material Symbols are stored by two-letter prefix, one "name pathdata" line per icon (see tools/gen_icons.py).
package string materialBucket(string name) pure nothrow @safe
{
	return "icons/material/" ~ (name.length >= 2 ? name[0 .. 2] : name) ~ ".txt";
}

package string findMaterialPath(string data, string name) pure nothrow @safe @nogc
{
	size_t i = 0;
	while (i < data.length)
	{
		size_t e = i;
		while (e < data.length && data[e] != '\n')
			e++;
		auto line = data[i .. e];
		if (line.length > name.length && line[0 .. name.length] == name && line[name.length] == ' ')
			return line[name.length + 1 .. $];
		i = e + 1;
	}
	return null;
}

package string materialSvg(string d) pure nothrow @safe
{
	return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -960 960 960"><path d="` ~ d ~ `"/></svg>`;
}

/// Why an SVG may not be used as an icon, or null. Icons are served from the app's origin, so
/// they must not run scripts or load anything.
package string svgProblem(string svg) pure @safe
{
	import std.algorithm : canFind, startsWith;
	import std.ascii : isAlpha, isWhite;
	import std.string : stripLeft, toLower;
	auto s = svg.stripLeft;
	if (s.startsWith("<?xml"))
	{
		import std.string : indexOf;
		auto e = s.indexOf("?>");
		s = e < 0 ? "" : s[e + 2 .. $].stripLeft;
	}
	if (!s.startsWith("<svg"))
		return "not an SVG (it must start with <svg)";
	auto l = svg.toLower;
	foreach (bad; ["<script", "<foreignobject", "<iframe", "<embed", "<object", "javascript:", "<!entity", "@import"])
		if (l.canFind(bad))
			return "it contains \"" ~ bad ~ "\"";
	// event handler attributes: whitespace, "on", letters, "="
	foreach (i; 1 .. l.length)
		if (isWhite(l[i - 1]) && l[i .. $].startsWith("on"))
		{
			size_t j = i + 2;
			while (j < l.length && isAlpha(l[j]))
				j++;
			while (j < l.length && isWhite(l[j]))
				j++;
			if (j > i + 2 && j < l.length && l[j] == '=')
				return "it has an event handler attribute (on...=)";
		}
	// references: only to fragments in the same file
	foreach (attr; ["href", "url("])
	{
		size_t from = 0;
		while (true)
		{
			import std.string : indexOf;
			auto k = l[from .. $].indexOf(attr);
			if (k < 0)
				break;
			size_t j = from + k + attr.length;
			while (j < l.length && (isWhite(l[j]) || l[j] == '=' || l[j] == '"' || l[j] == '\''))
				j++;
			if (j < l.length && l[j] != '#')
				return "it refers to another file (" ~ attr ~ " must point to #id)";
			from = j;
		}
	}
	return null;
}

/// The route handler body: the SVG of `set/name.svg`, optionally with `fill` (a #hex color or a
/// color name) on the root element. Returns null for an unknown icon.
package string iconResponse(string set, string file, string fill)
{
	import std.algorithm : endsWith, all;
	import std.ascii : isAlphaNum, isHexDigit;
	if (!file.endsWith(".svg"))
		return null;
	auto svg = iconSvg(set ~ "/" ~ file[0 .. $ - 4]);
	if (svg is null)
		return null;
	bool okFill = fill.length && fill.length <= 32 && ((fill[0] == '#' && fill[1 .. $].all!isHexDigit && (fill.length == 4 || fill.length == 7 || fill.length == 9))
		|| fill.all!isAlphaNum);
	if (okFill)
	{
		import std.algorithm : canFind;
		import std.string : indexOf;
		auto at = svg.indexOf("<svg");
		auto end = at < 0 ? -1 : svg[at .. $].indexOf('>');
		// an icon whose root already sets fill keeps it (a second attribute would be invalid XML)
		if (end > 0 && !svg[at .. at + end].canFind("fill="))
			svg = svg[0 .. at + 4] ~ ` fill="` ~ fill ~ `"` ~ svg[at + 4 .. $];
	}
	return svg;
}

/// Checks an icon given to an element: an unknown `:set/name:` is logged once (the browser
/// would show an empty box). Returns the icon unchanged.
package string checkIcon(string spec) nothrow
{
	try
	{
		auto parts = splitIconName(spec);
		if (parts.length == 2 && !hasIcon(parts[0] ~ "/" ~ parts[1]))
		{
			import streamlitd.calendar : logOnce;
			logOnce("icon " ~ spec ~ " is not compiled in: write icon!\"" ~ spec ~ "\" (or list it in bundleIcons!)" ~
				(parts[0] == "material" ? "" : ", or registerIcon(\"" ~ parts[0] ~ "/" ~ parts[1] ~ "\", svg)"));
		}
	}
	catch (Exception) {}
	return spec;
}

unittest
{
	assert(splitIconName(":material/home:") == ["material", "home"]);
	assert(splitIconName(":acme/logo-2:") == ["acme", "logo-2"]);
	assert(splitIconName("🏠") is null);
	assert(splitIconName(":material/home") is null);
	assert(splitIconName(":Material/home:") is null);
	assert(splitIconName(":a/b/c:") is null);
	assert(splitIconName("https://x/y:") is null);

	// the built-in set, and icon! for one outside it
	assert(hasIcon(":material/home:") && hasIcon("material/check_circle"));
	string r = icon!":material/rocket:";
	assert(r == ":material/rocket:" && hasIcon(r)); // registered before main/unittests run
	assert(!hasIcon(":material/hourglass_empty:")); // not named anywhere
	static immutable more = bundleIcons!(":material/airplane_ticket:", ":material/anchor:");
	assert(more == [":material/airplane_ticket:", ":material/anchor:"]);
	assert(hasIcon(":material/anchor:"));
	static assert(!__traits(compiles, icon!":material/no_such_icon_x:"));
	static assert(!__traits(compiles, icon!"home"));

	// served SVG, with a fill for the favicon
	auto s = iconResponse("material", "home.svg", null);
	assert(s.length > 100 && s[0 .. 4] == "<svg");
	assert(iconResponse("material", "home.svg", "#ff4b4b")[0 .. 20] == `<svg fill="#ff4b4b" `);
	assert(iconResponse("material", "home.svg", `red" onload="x`)[0 .. 5] == "<svg ");
	assert(iconResponse("material", "nope.svg", null) is null);
	assert(iconResponse("material", "home", null) is null);

	// app icons: checked
	registerIcon("acme/dot", `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><circle cx="5" cy="5" r="4"/></svg>`);
	assert(hasIcon(":acme/dot:"));
	import std.algorithm : canFind;
	import std.exception : assertThrown;
	assertThrown(registerIcon("acme/x", `<svg onload="alert(1)"/>`));
	assertThrown(registerIcon("acme/x", `<svg><script>alert(1)</script></svg>`));
	assertThrown(registerIcon("acme/x", `<svg><image href="https://evil/x.png"/></svg>`));
	assertThrown(registerIcon("acme/x", `<div/>`));
	assertThrown(registerIcon("Acme/x", `<svg/>`));
	// ?fill= on an icon whose root has its own fill: left as it is
	registerIcon("acme/teal", `<svg xmlns="http://www.w3.org/2000/svg" fill="teal" viewBox="0 0 10 10"><circle cx="5" cy="5" r="4"/></svg>`);
	auto teal = iconResponse("acme", "teal.svg", "#ff0000");
	assert(!teal.canFind("#ff0000") && teal.canFind(`fill="teal"`));
	assert(iconResponse("acme", "dot.svg", "#ff0000").canFind(`<svg fill="#ff0000"`));
	assert(svgProblem(`<?xml version="1.0"?><svg><use href="#a"/><path style="fill:url(#g)"/></svg>`) is null);
	assert(svgProblem(`<svg><a xlink:href="javascript:alert(1)"/></svg>`) !is null);
}
