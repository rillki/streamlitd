/// `dub test` (run-tests.sh): in a build without the dub versions StreamlitdPlotly and
/// StreamlitdMaps, st.plotlyChart and st.map show an error naming the version, and the app runs on.
module checks;

import streamlitd;

void optInApp(St st)
{
	st.plotlyChart(`{"data": []}`);
	auto df = new DataFrame().addColumn("lat", [43.2]).addColumn("lon", [76.9]);
	st.map(df);
	st.write("still running");
}

unittest
{
	import std.algorithm : canFind;
	auto at = new AppTest(&optInApp).run();
	assert(at.lastStatus == RunStatus.ok);
	auto errs = at.elements("alert");
	assert(errs.length == 2);
	assert(errs[0]["body"].get!string.canFind("StreamlitdPlotly"));
	assert(errs[1]["body"].get!string.canFind("StreamlitdMaps"));
	assert(at.elements("plotly").length == 0 && at.elements("map").length == 0);
	assert(at.markdowns[$ - 1] == "still running");
}
