/// Multipage apps: `st.navigation`, `Page`, `st.switchPage`, `st.pageLink`.
module streamlitd.pages;

import std.functional : toDelegate;
import std.traits : isCallable;
import vibe.data.json;

import streamlitd.delta : St;
import streamlitd.session : AppFn;
import streamlitd.util;

/// A page of a multipage app.
struct Page
{
	AppFn fn;
	string title;
	string icon;
	string urlPath;   /// defaults to a slug of the title
	bool isDefault;
	/// Group heading in the navigation: a heading in the sidebar, a dropdown in the top bar
	/// (Streamlit's `st.navigation({"Section": [...]})`). Pages of a section should be adjacent.
	string section;
	/// A small counter or label next to the page in the navigation, e.g. "3" unread (streamlitd
	/// only). Set it in each run, like the rest of the navigation.
	string badge;
	/// Only users with one of these roles may open the page (streamlitd only). Others don't see
	/// it in the navigation; opening its URL sends anonymous visitors to the login page and shows
	/// other users an error. Empty = everybody.
	string[] roles;

	this(void function(St) fn, string title, string icon = null, string urlPath = null, bool isDefault = false,
		string section = null, string badge = null, string[] roles = null)
	{
		this(toDelegate(fn), title, icon, urlPath, isDefault, section, badge, roles);
	}

	this(AppFn fn, string title, string icon = null, string urlPath = null, bool isDefault = false,
		string section = null, string badge = null, string[] roles = null)
	{
		this.roles = roles;
		this.badge = badge;
		this.fn = fn;
		this.title = title;
		this.icon = icon;
		this.urlPath = urlPath;
		this.isDefault = isDefault;
		this.section = section;
	}

	/// Run the page's function.
	void run(St st) { fn(st); }
}

/// URL slug of a title.
string slugify(string title)
{
	import std.uni : toLower, isAlphaNum;
	string r;
	bool dash;
	foreach (dchar c; title.toLower)
	{
		if (isAlphaNum(c))
		{
			import std.conv : to;
			r ~= c.to!string;
			dash = false;
		}
		else if (!dash && r.length)
		{
			r ~= "-";
			dash = true;
		}
	}
	while (r.length && r[$ - 1] == '-')
		r = r[0 .. $ - 1];
	return r;
}

/// The error shown on a page the user may not open (also used by `st.requireRole`).
package string noAccessMessage(const string[] roles, bool loggedIn)
{
	import std.algorithm : map;
	import std.array : join;
	import streamlitd.text : escapeMarkdown;
	if (!loggedIn || !roles.length)
		return "Log in to see this page.";
	return "You need the " ~ roles.map!(r => "**" ~ escapeMarkdown(r) ~ "**").join(" or ") ~ " role to see this page.";
}

/// Page elements mixed into `St`.
mixin template PageElements()
{

	/// `st.navigation` — declares the pages and returns the selected one; call `.run(st)` on it.
	/// `position`: "sidebar", "top" (links in the header bar; sections become dropdowns, and on
	/// narrow screens everything moves into a ☰ menu) or "hidden". Group pages with `Page.section`.
	/// `sections`: "headings" (default) or "collapsible": in the sidebar, sections fold, and the
	/// current page's section is open. Pages with `roles` are left out for users without one of
	/// them (see `Page.roles`).
	Page navigation(Page[] pages, string position = "sidebar", string sections = "headings")
	{
		if (sections != "headings" && sections != "collapsible")
			throw new StreamlitAPIException(`navigation() sections must be "headings" or "collapsible"`);
		if (pages.length == 0)
			throw new StreamlitAPIException("navigation() needs at least one page");
		if (position != "sidebar" && position != "top" && position != "hidden")
			throw new StreamlitAPIException(`navigation() position must be "sidebar", "top" or "hidden", not "` ~ position ~ `"`);
		// pages the user may not open are left out; asking for one by its URL is handled below
		Page[] all = pages;
		Page wanted;
		bool wantedFound;
		foreach (ref p; all)
		{
			if (p.urlPath.length == 0)
				p.urlPath = slugify(p.title);
			if (p.urlPath == sess.pagePath && sess.pagePath.length)
			{
				wanted = p;
				wantedFound = true;
			}
		}
		pages = null;
		foreach (p; all)
			if (mayOpen(p))
				pages ~= p;
		if (!pages.length || (wantedFound && !mayOpen(wanted)))
		{
			// anonymous visitors log in and come back; others get an error, the menu still works
			auto denied = wantedFound && !mayOpen(wanted) ? wanted : all[0];
			if (!user.isLoggedIn && sess.authEnabled)
				login();
			if (pages.length)
				navigationOf(pages, position, sections, size_t.max, denied);
			else
				navigationOf([denied], "hidden", sections, 0, denied); // nothing to offer: no menu
			import streamlitd.pages : noAccessMessage;
			auto msg = noAccessMessage(denied.roles, user.isLoggedIn);
			return Page((St st) { st.error(msg, ":material/lock:"); }, denied.title, denied.icon, denied.urlPath);
		}
		size_t sel = size_t.max;
		foreach (i, p; pages)
			if (p.urlPath == sess.pagePath && sess.pagePath.length)
				sel = i;
		return navigationOf(pages, position, sections, sel);
	}

	private bool mayOpen(const ref Page p)
	{
		import std.algorithm : any;
		return !p.roles.length || p.roles.any!(r => user.hasRole(r));
	}

	// send the navigation for `pages` (all of which the user may open) and return the selected
	// one; `sel` = size_t.max: the default page. `denied`: a page shown with an error instead.
	private Page navigationOf(Page[] pages, string position, string sections, size_t sel, Page denied = Page.init)
	{
		size_t def = 0;
		foreach (i, ref p; pages)
			if (p.isDefault)
				def = i;
		if (sel == size_t.max)
			sel = def;
		sess.navPagePaths = null;
		sess.navPageTitles = null;
		auto list = Json.emptyArray;
		foreach (i, p; pages)
		{
			sess.navPagePaths ~= p.urlPath;
			sess.navPageTitles ~= p.title;
			list ~= jo("title", p.title, "icon", iconSrc(p.icon), "urlPath", i == def ? "" : p.urlPath, "section", p.section,
				"badge", p.badge);
		}
		auto cur = denied.title.length ? denied : pages[sel];
		// a denied page keeps the address that was asked for ("" at the root: the URL doesn't jump)
		immutable curPath = denied.title.length ? (sess.pagePath.length ? sess.pagePath : "") : sel == def ? "" : pages[sel].urlPath;
		// breadcrumbs: default page › section › current page
		auto crumbs = Json.emptyArray;
		if (curPath.length)
			crumbs ~= jo("label", pages[def].title, "urlPath", "");
		if (cur.section.length)
			crumbs ~= jo("label", cur.section);
		crumbs ~= jo("label", cur.title, "urlPath", curPath);
		sess.navCrumbs = crumbs;
		sess.send(jo("type", "navigation", "pages", list, "current", curPath,
			"position", position, "title", cur.title, "sections", sections));
		return pages[sel];
	}

	/// `st.switch_page` — switch to another page and rerun. `page` is a page's url path (`"config"`) or
	/// its title (`"Settings"`); anything else is turned into a url path (`"My page"` → `"my-page"`).
	void switchPage(string page)
	{
		auto target = slugify(page);
		bool found;
		foreach (i, p; sess.navPagePaths) // an exact url path wins over a title
			if (p == page)
			{
				target = p;
				found = true;
			}
		if (!found)
			foreach (i, t; sess.navPageTitles)
				if (t == page && i < sess.navPagePaths.length)
				{
					target = sess.navPagePaths[i];
					break;
				}
		sess.pagePath = target;
		sess.send(jo("type", "set_page", "urlPath", target));
		rerun();
	}

	/// `st.page_link`
	void pageLink(string urlPath, string label, string icon = null)
	{
		emit(jo("kind", "page_link", "urlPath", urlPath, "label", label, "icon", iconSrc(icon)));
	}

	/// Breadcrumbs for the current page, from `st.navigation`: the default page › the page's
	/// section › the page (streamlitd only). Call it after `st.navigation`, e.g. at the top of a page.
	void breadcrumbs()
	{
		if (sess.navCrumbs.type != Json.Type.array)
			throw new StreamlitAPIException("breadcrumbs() without arguments needs st.navigation() first; " ~
				"or pass the trail: breadcrumbs([\"Reports\", \"Q3\"], [\"reports\", null])");
		emit(jo("kind", "breadcrumbs", "items", sess.navCrumbs));
	}

	/// Breadcrumbs with an explicit trail (streamlitd only). `urlPaths[i]` makes item i a link to
	/// that app page (null or missing: plain text); the last item is the current position.
	void breadcrumbs(string[] labels, string[] urlPaths = null)
	{
		if (urlPaths.length > labels.length)
			throw new StreamlitAPIException("breadcrumbs(): more urlPaths than labels");
		auto items = Json.emptyArray;
		foreach (i, l; labels)
			items ~= jo("label", l, "urlPath", i < urlPaths.length ? urlPaths[i] : null);
		emit(jo("kind", "breadcrumbs", "items", items));
	}

	/// The user menu in the header bar: the logged-in user's picture (or initials) and name, opening
	/// a menu with `items` and "Log out". Returns the item clicked in this run, otherwise null.
	/// Signed out, it shows a "Log in" button; without `[auth]` configured it shows nothing.
	/// It is always placed in `st.topbar`, wherever it is called. With `account`, users from the
	/// user store also get "Account settings" (name, email, password: `/auth/account`). `rerun` and
	/// `appearance` add "Rerun" and "Appearance…" (the header's rerun and appearance buttons, e.g. with
	/// `[ui] rerunButton = "hidden"`).
	string userMenu(string[] items = null, bool logout = true, string key = null, bool account = true,
		bool rerun = false, bool appearance = false)
	{
		import std.array : join;
		auto u = user;
		auto tb = topbar;
		auto id = tb.widgetId("user_menu", key, items.join("\x01"));
		auto shown = u.name.length ? u.name : u.email.length ? u.email : u.sub;
		auto p = jo("items", items, "auth", sess.authEnabled, "logout", logout && sess.authEnabled,
			"loggedIn", u.isLoggedIn, "name", shown, "email", u.email,
			"account", account && u.isLoggedIn && sess.user["store"].opt!bool(false),
			"rerun", rerun, "appearance", appearance);
		if (u.isLoggedIn && sess.user["picture"].type == Json.Type.string)
			p["picture"] = sess.user["picture"];
		return tb.widget!string("user_menu", id, key, null, (string v) => Json(v), (Json j) {
			auto s = j.get!string;
			foreach (it; items)
				if (it == s)
					return s;
			throw new StreamlitAPIException("not a menu item");
		}, null, p, true);
	}
}

unittest
{
	assert(slugify("Sales Dashboard!") == "sales-dashboard");
	assert(slugify("  Hello  World ") == "hello-world");
}
