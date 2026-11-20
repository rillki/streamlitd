/// Partial reruns: `st.fragment`, `st.dialog`, and the `st.status` container.
module streamlitd.fragments;

import vibe.data.json;
import streamlitd.delta : St;
import streamlitd.util;

/// Handle returned by `st.fragment`: rerun that fragment on demand. Keep it (e.g. in
/// `st.session` or your own registry) and call `refresh()` from anywhere: a file watcher, a queue
/// consumer, a background thread. Thread-safe; does nothing once the browser tab is closed or the
/// fragment is no longer drawn. For events that concern every open tab, use `refreshOn` with
/// `refreshFragments(topic)` instead.
struct FragmentRef
{
	private import streamlitd.session : AppSession;
	private AppSession sess;
	private string fid;

	/// Rerun the fragment now (without waiting for `runEvery`). Returns whether it was queued.
	bool refresh()
	{
		return sess !is null && sess.requestFragmentRefresh(fid);
	}

	/// Is the fragment still on an open page? (Its last full run drew it.)
	bool alive()
	{
		return sess !is null && !sess.isClosed() && sess.isFragmentKnown(fid);
	}

	/// The fragment's id (`"fk:<key>"` with a `key`).
	@property string id() const { return fid; }
}

/// Rerun every fragment drawn with `refreshOn: topic`, in every open browser tab, now, without
/// waiting for `runEvery`. Thread-safe: call it from API routes, background threads, file
/// watchers or app code. Returns the number of fragments queued.
size_t refreshFragments(string topic)
{
	import streamlitd.session : AppSession;
	import streamlitd.liveregistry : liveSessions;
	size_t n;
	foreach (o; liveSessions())
		n += (cast(AppSession) o).refreshTopic(topic);
	return n;
}

/// Handle returned by `st.status`: a container (use it like `st`) whose label/state can change.
final class StatusContainer
{
	/// The container; `alias this` lets you call `s.write(...)` or `with (s) { ... }`.
	St container;
	alias container this;
	private int[] path;
	private string label_, state_;
	private bool expanded_;

	package this(St c, int[] path, string label, string state, bool expanded)
	{
		container = c;
		this.path = path;
		label_ = label;
		state_ = state;
		expanded_ = expanded;
	}

	/// Change label, state ("running", "complete", "error") and/or expansion (-1 = keep, 0/1).
	void update(string label = null, string state = null, int expanded = -1)
	{
		if (label !is null) label_ = label;
		if (state !is null) state_ = state;
		if (expanded >= 0) expanded_ = expanded != 0;
		container.sess.checkInterrupt();
		container.sess.sendDelta(path, jo("kind", "block", "block", "status", "label", label_, "state", state_,
			"expanded", expanded_, "update", true));
	}
}

/// Fragment-related elements mixed into `St`.
mixin template FragmentElements()
{
	/// `st.fragment`: the body reruns on its own when a widget inside it changes, without
	/// rerunning the whole app. `runEvery` (seconds) reruns it periodically (live dashboards).
	/// Pass a lambda `(St f) { ... }`; for a named function use `toDelegate(&fn)`.
	/// Event-driven updates (streamlitd only): `refreshWhen` is asked each time a `runEvery` run
	/// is due, and `false` skips that run (nothing runs, nothing is sent) until the next period; it
	/// runs on the server's event loop, so keep it light (a version counter, a file's modification
	/// time). `refreshOn` subscribes the fragment to topics (comma-separated), which
	/// `refreshFragments(topic)` reruns at once in every open tab, from any thread. The returned
	/// `FragmentRef` reruns this fragment in this tab with `refresh()`.
	FragmentRef fragment(void delegate(St) body_, double runEvery = 0, string key = null,
		bool delegate() refreshWhen = null, string refreshOn = null)
	{
		import std.algorithm : map, filter;
		import std.array : array, split;
		import std.string : strip;
		auto topics = refreshOn.split(",").map!(t => t.strip).filter!(t => t.length > 0).array;
		auto blk = emitBlock("fragment", jo("runEvery", runEvery));
		auto fid = key.length ? "fk:" ~ key : "f:" ~ pathKey(blk.path);
		sess.registerFragment(fid, body_, blk.path.dup, formId, runEvery, refreshWhen, topics);
		blk.fragmentId = fid;
		body_(blk);
		return FragmentRef(sess, fid);
	}


	/// `st.dialog`: shows a modal dialog. Its widgets rerun only the dialog. The dialog stays
	/// open while it reruns and closes on the next full rerun in which it is not opened again
	/// (e.g. after `st.rerun()`), or when the user dismisses it.
	/// Called while a dialog's body runs, it opens a dialog on top of that one (streamlitd only):
	/// Esc and × close the top one, and the one below keeps its state.
	///
	/// `openKey` opens the dialog from a session value: it shows while `st.session[openKey]` is
	/// set (to anything but `false` or null, e.g. the id of the record being edited), and closing
	/// it with ×, Esc or a click outside removes the key. `st.closeDialog()` closes it from its
	/// body, e.g. after Save:
	/// ---
	/// if (st.button("Edit")) st.session["editing"] = ticket.id;
	/// st.dialog("Edit ticket", (St d) {
	///     ...
	///     if (d.button("Save")) { save(); d.closeDialog(); }
	/// }, openKey: "editing");
	/// ---
	/// `onDismiss` runs when the user closes the dialog with ×, Esc or a click outside (after
	/// `openKey` is removed), for other cleanup. A dialog opened with a plain
	/// `if (st.session.get!bool("editing")) st.dialog(...)` needs it, or it opens again on the
	/// next full rerun: `onDismiss: { st.session.remove("editing"); }`.
	void dialog(string title, void delegate(St) body_, string width = "small", bool dismissible = true,
		string key = null, void delegate() onDismiss = null, string openKey = null)
	{
		if (openKey.length && !dialogKeySet(openKey))
			return;
		// nested: inside the innermost dialog whose body is running; otherwise the dialog layer
		auto parent = sess.dialogStack.length ? sess.dialogStack[$ - 1] : new St(sess, [3]);
		auto fid = "d:" ~ (key.length ? key : title);
		auto props = jo("title", title, "width", width, "dismissible", dismissible);
		auto dismiss = onDismiss;
		if (openKey.length)
		{
			auto s = sess;
			dismiss = () {
				s.session.remove(openKey);
				if (onDismiss !is null)
					onDismiss();
			};
			sess.dialogOpenKeys[fid] = openKey;
		}
		else
			sess.dialogOpenKeys.remove(fid);
		if (dismiss !is null && dismissible)
		{
			// a trigger without an element of its own: the browser sends it when the dialog is closed
			auto did = fid ~ ":dismiss";
			WidgetMeta m;
			m.onChange = dismiss;
			m.trigger = true;
			sess.newWidgetMeta[did] = m;
			sess.seenIds[did] = true;
			props["dismissId"] = did;
		}
		auto blk = parent.emitBlock("dialog", props);
		sess.registerFragment(fid, body_, blk.path.dup, null, 0);
		blk.fragmentId = fid;
		sess.dialogStack ~= blk;
		sess.dialogFids ~= fid;
		scope (exit)
		{
			sess.dialogStack = sess.dialogStack[0 .. $ - 1];
			sess.dialogFids = sess.dialogFids[0 .. $ - 1];
		}
		body_(blk);
	}

	/// Close the dialog whose body is running: remove its `openKey` (if it has one) and rerun the
	/// whole app, in which the dialog is not drawn again. A dialog below a nested one stays open
	/// when it is opened from session state (e.g. its own `openKey`).
	void closeDialog()
	{
		import streamlitd.errors : StreamlitAPIException;
		string fid;
		if (sess.dialogFids.length)
			fid = sess.dialogFids[$ - 1];
		else if (sess.runningFragment && sess.currentFragment.length > 2 && sess.currentFragment[0 .. 2] == "d:")
			fid = sess.currentFragment;
		if (!fid.length)
			throw new StreamlitAPIException("closeDialog() must be called inside a dialog's body");
		if (auto k = fid in sess.dialogOpenKeys)
			sess.session.remove(*k);
		rerun();
	}

	private bool dialogKeySet(string k)
	{
		import std.variant : Variant;
		if (!sess.session.has(k))
			return false;
		auto v = sess.session[k];
		if (!v.hasValue || v.peek!(typeof(null)) !is null)
			return false;
		if (auto b = v.peek!bool)
			return *b;
		return true;
	}


	/// `st.status`: an expandable container showing the state of a long task.
	StatusContainer status(string label, bool expanded = false, string state = "running")
	{
		auto c = emitBlock("status", jo("label", label, "state", state, "expanded", expanded));
		return new StatusContainer(c, c.path.dup, label, state, expanded);
	}
}
