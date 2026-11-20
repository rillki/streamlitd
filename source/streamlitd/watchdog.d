/// Finds runs that hold a thread: a call that blocks (a driver without vibe.d support,
/// `Thread.sleep`, a long loop) stops every other session on the same thread. A watchdog task on
/// each thread wakes every 250 ms; when it wakes late, something held the thread that long, and
/// it logs the page run last on that thread, so you know where `blocking(...)` is needed.
/// `[server] slowRunWarningMs` sets the threshold (default 1000; 0 = off).
module streamlitd.watchdog;

import core.time : Duration, MonoTime, msecs;

private enum period = 250.msecs;

// what this thread ran last (module-level variables are thread-local in D)
private string t_lastRun;

/// Note what this thread runs now (called at the start of every app run).
package void noteRun(string pagePath, string fragmentId) nothrow
{
	auto p = pagePath.length ? pagePath : "/";
	t_lastRun = fragmentId.length ? p ~ " (" ~ fragmentId ~ ")" : p;
}

/// Start the watchdog on the calling thread and on every worker thread.
package void startWatchdogs(uint thresholdMs, bool workers)
{
	import vibe.core.core : runTask, runWorkerTaskDist;
	if (!thresholdMs)
		return;
	runTask(&watch, thresholdMs);
	if (workers)
		runWorkerTaskDist(&watch, thresholdMs);
}

private void watch(uint thresholdMs) nothrow
{
	import vibe.core.core : sleep;
	immutable threshold = thresholdMs.msecs;
	MonoTime[string] logged;
	auto last = MonoTime.currTime;
	while (true)
	{
		try
			sleep(period);
		catch (Exception)
			return;
		immutable now = MonoTime.currTime;
		immutable held = heldFor(last, now);
		last = now;
		if (held < threshold)
			continue;
		auto what = t_lastRun;
		if (!shouldLog(logged, what, now))
			continue;
		try
		{
			import std.stdio : stderr;
			stderr.writeln("streamlitd: ", slowRunMessage(what, held));
		}
		catch (Exception) {}
	}
}

/// How long the thread was held, from the time the watchdog went to sleep and woke up.
package Duration heldFor(MonoTime slept, MonoTime woke) nothrow @nogc
{
	auto late = woke - slept - period;
	return late < Duration.zero ? Duration.zero : late;
}

/// Once per page and minute.
package bool shouldLog(ref MonoTime[string] logged, string what, MonoTime now) nothrow
{
	import core.time : minutes;
	if (auto t = what in logged)
		if (now - *t < 1.minutes)
			return false;
	if (logged.length > 1000)
		logged = null;
	logged[what] = now;
	return true;
}

package string slowRunMessage(string what, Duration held) nothrow
{
	import std.format : format;
	try
		return format!"a thread was held for %.1f s%s; calls that block (drivers without vibe.d support, Thread.sleep, long loops) stall other sessions on it: wrap them in blocking(...)"(
			held.total!"msecs" / 1000.0, what.length ? ", last run on it: page " ~ what : "");
	catch (Exception)
		return "a thread was held for a long time";
}

unittest
{
	auto t0 = MonoTime.currTime;
	assert(heldFor(t0, t0 + 250.msecs) == Duration.zero);
	assert(heldFor(t0, t0 + 2050.msecs) == 1800.msecs);
	assert(heldFor(t0, t0 + 10.msecs) == Duration.zero);
	MonoTime[string] logged;
	assert(shouldLog(logged, "/reports", t0));
	assert(!shouldLog(logged, "/reports", t0 + 30_000.msecs));
	assert(shouldLog(logged, "/other", t0 + 30_000.msecs));
	assert(shouldLog(logged, "/reports", t0 + 61_000.msecs));
	auto m = slowRunMessage("/reports", 1800.msecs);
	import std.algorithm : canFind;
	assert(m.canFind("held for 1.8 s, last run on it: page /reports") && m.canFind("blocking(...)"), m);
	noteRun("", "f1");
	assert(t_lastRun == "/ (f1)");
}
