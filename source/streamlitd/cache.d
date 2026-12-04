/// Caching: `cacheData!fn(args)` and `cacheResource!fn(args)`.
module streamlitd.cache;

import std.conv : to;
import std.datetime : Clock, SysTime;
import std.traits;
import std.variant;
import core.time : Duration, seconds;
import core.sync.mutex : Mutex;

private struct Entry
{
	Variant value;
	SysTime created;
}

private __gshared Entry[string][string] caches; // function id -> args key -> entry
private __gshared Mutex cacheLock;
shared static this() { cacheLock = new Mutex; }

/// A value being computed: other callers wait for it instead of computing it again.
private final class Flight
{
	import vibe.core.sync : ManualEvent;
	shared(ManualEvent) ev;
	shared bool done;
}
private __gshared Flight[string] inflight; // "<function id>\x1e<args key>" -> computation (under cacheLock)

/// Wait until `f` is done: vibe.d tasks yield; plain threads (tests, `main`) sleep briefly.
private void waitFor(Flight f)
{
	import core.atomic : atomicLoad;
	import vibe.core.task : Task;
	if (Task.getThis() == Task.init)
	{
		import core.thread : Thread;
		import core.time : msecs;
		while (!atomicLoad(f.done))
			Thread.sleep(1.msecs);
		return;
	}
	auto c = f.ev.emitCount;
	while (!atomicLoad(f.done))
		c = f.ev.wait(c);
}

private string argsKey(Args...)(Args args)
{
	import vibe.data.json : serializeToJsonString;
	string k;
	foreach (a; args)
	{
		static if (__traits(compiles, serializeToJsonString(a)))
			k ~= serializeToJsonString(a) ~ "\x1f";
		else
			k ~= a.to!string ~ "\x1f";
	}
	return k;
}

private ReturnType!fn cachedCall(alias fn, long ttlSeconds, size_t maxEntries)(Parameters!fn args)
{
	import core.atomic : atomicStore;
	import vibe.core.sync : createSharedManualEvent;
	enum id = fullyQualifiedName!fn ~ "#" ~ ttlSeconds.to!string;
	auto k = argsKey(args);
	auto fk = id ~ "\x1e" ~ k;
	for (;;)
	{
		auto now = Clock.currTime;
		Flight f;
		bool mine;
		synchronized (cacheLock)
		{
			if (auto c = id in caches)
				if (auto e = k in *c)
				{
					if (ttlSeconds == 0 || now - e.created < ttlSeconds.seconds)
						return e.value.get!(ReturnType!fn);
					(*c).remove(k);
				}
			// several sessions missing the same key at once compute it once; the others wait
			if (auto p = fk in inflight)
				f = *p;
			else
			{
				f = new Flight;
				f.ev = createSharedManualEvent();
				inflight[fk] = f;
				mine = true;
			}
		}
		if (!mine)
		{
			waitFor(f);
			continue; // now cached; or the computation failed and this caller tries itself
		}
		scope (exit)
		{
			synchronized (cacheLock)
				inflight.remove(fk);
			atomicStore(f.done, true);
			f.ev.emit();
		}
		auto v = fn(args); // outside the lock
		synchronized (cacheLock)
			storeEntry(id, k, Variant(v), now, maxEntries);
		return v;
	}
}

private void storeEntry(string id, string k, Variant v, SysTime now, size_t maxEntries)
{
	if (id !in caches)
		caches[id] = null;
	if (maxEntries > 0 && caches[id].length >= maxEntries)
	{
		// evict the oldest entry
		string oldest;
		SysTime t = SysTime.max;
		foreach (kk, e; caches[id])
			if (e.created < t)
			{
				t = e.created;
				oldest = kk;
			}
		caches[id].remove(oldest);
	}
	caches[id][k] = Entry(v, now);
}

/// Memoize `fn` by its arguments (`@st.cache_data`). Shared between all sessions; like
/// Streamlit, callers get a copy (pandaframe's `DataFrame`/`Series` via `copy()`, which is copy-on-write and
/// cheap; arrays and other types via `.dup`) so mutating the
/// result does not change the cache. `ttlSeconds` = 0 means no expiry; `maxEntries` = 0 means unbounded.
template cacheData(alias fn, long ttlSeconds = 0, size_t maxEntries = 0)
{
	ReturnType!fn cacheData(Parameters!fn args)
	{
		auto v = cachedCall!(fn, ttlSeconds, maxEntries)(args);
		// `v.dup()` with parentheses: for a class method, `typeof(v.dup)` is the function's type, which
		// would silently skip the copy and share the cached object
		static if (is(ReturnType!fn : imported!"pandaframe".DataFrame) || is(ReturnType!fn : imported!"pandaframe".Series))
			return v is null ? v : v.copy();
		else static if (is(typeof(v.dup()) : ReturnType!fn))
			return v is null ? v : v.dup();
		else
			return v;
	}
}

/// Shared resource cache (`@st.cache_resource`): the same object is returned to every session.
template cacheResource(alias fn)
{
	ReturnType!fn cacheResource(Parameters!fn args)
	{
		return cachedCall!(fn, 0, 0)(args);
	}
}

/// Clear the cache of one function.
void cacheClear(alias fn)()
{
	enum prefix = fullyQualifiedName!fn ~ "#";
	synchronized (cacheLock)
		removePrefix(prefix);
}

private void removePrefix(string prefix)
{
	string[] dead;
	foreach (k, _; caches)
		if (k.length >= prefix.length && k[0 .. prefix.length] == prefix)
			dead ~= k;
	foreach (k; dead)
		caches.remove(k);
}

/// Clear all caches (`st.cache_data.clear()`).
void clearAllCaches()
{
	synchronized (cacheLock)
		caches = null;
}

version (unittest)
{
	private int calls;
	private int square(int x) { calls++; return x * x; }
	private int[] arr(string s, int n) { calls++; return new int[n]; }
}

unittest
{
	calls = 0;
	assert(cacheData!square(3) == 9);
	assert(cacheData!square(3) == 9);
	assert(calls == 1);
	assert(cacheData!square(4) == 16);
	assert(calls == 2);
	cacheClear!square();
	assert(cacheData!square(3) == 9);
	assert(calls == 3);
	assert(cacheData!arr("a", 2).length == 2);
	assert(cacheData!arr("a", 2).length == 2);
	assert(calls == 4);
	clearAllCaches();
	// cacheData hands out copies, cacheResource the shared object
	auto a1 = cacheData!arr("b", 3);
	a1[0] = 42;
	assert(cacheData!arr("b", 3)[0] == 0);
	auto r1 = cacheResource!arr("c", 1);
	r1[0] = 7;
	assert(cacheResource!arr("c", 1)[0] == 7);
	clearAllCaches();
	cacheData!(square, 0, 1)(1);
	cacheData!(square, 0, 1)(2);
	assert(caches.values[0].length == 1);
}

unittest
{
	// several threads missing the same key at once: computed once, the others wait for it
	import core.atomic : atomicOp, atomicLoad;
	import core.thread : Thread;
	import core.time : msecs;
	import std.algorithm : all;
	static shared int computed;
	static int slow(int x) { atomicOp!"+="(computed, 1); Thread.sleep(150.msecs); return x * 10; }
	cacheClear!slow();
	int[8] got;
	Thread[] ts;
	Thread worker(size_t i) { return new Thread({ got[i] = cacheData!slow(4); }); } // one i per thread
	foreach (i; 0 .. 8)
	{
		auto t = worker(i);
		ts ~= t;
		t.start();
	}
	foreach (t; ts)
		t.join();
	assert(atomicLoad(computed) == 1, atomicLoad(computed).to!string);
	assert(got[].all!(v => v == 40));
	// a computation that throws lets the next caller try again
	static shared int tries;
	static int flaky(int x) { if (atomicOp!"+="(tries, 1) == 1) throw new Exception("first try fails"); return x; }
	import std.exception : assertThrown;
	assertThrown(cacheData!flaky(1));
	assert(cacheData!flaky(1) == 1 && atomicLoad(tries) == 2);
}
