/// Tutorial app: a small sales dashboard. docs/tutorial.md builds it step by step.
import streamlitd;
import std.array : array;
import std.conv : to;
import std.format : format;

// --- Step 2: load the data once; cached across reruns and sessions --------------------
DataFrame loadSales(string path)
{
	return readCsv(path, dtype: ["date": DType.date]);
}

void app(St st)
{
	// --- Step 8: page config, design style and color scheme--------------------------------------
	st.setPageConfig(title: "Sales dashboard", icon: ":material/monitoring:", layout: Layout.wide);
	auto design = st.sidebar.selectbox("Design style", designNames(), key: "design");
	auto scheme = st.sidebar.selectbox("Color scheme", colorSchemeNames(), key: "scheme");
	st.setTheme(scheme: scheme, design: design);

	// --- Step 1: text ------------------------------------------------------------------
	st.title("Sales dashboard");
	st.caption("A streamlitd tutorial app. Every interaction reruns this function from the top.");

	// --- Step 2 + 6: cached CSV plus rows added through the form (kept in session state) --
	auto sales = cacheData!loadSales("data/sales.csv"); // a copy: safe to modify
	if (auto added = st.session.get!(Json[][])("added"))
		sales = withJsonRows(sales, added);

	// --- Step 3: sidebar filters --------------------------------------------------------
	st.sidebar.header("Filters");
	auto regions = st.sidebar.multiselect("Regions", ["North", "South", "East", "West"],
		["North", "South", "East", "West"]);
	auto product = st.sidebar.pills("Product", ["Widget", "Gadget", "Gizmo"]);
	auto view = sales[sales["region"].isin(regions)];
	if (product !is null)
		view = view[view["product"].eq(product)];

	// --- Step 4: key metrics in columns ------------------------------------------------
	auto m = st.columns(3);
	m[0].metric("Revenue", format("$%,.0f", view["revenue"].sum()));
	m[1].metric("Units sold", format("%,d", view["units"].sum!long));
	m[2].metric("Orders", cast(long) view.length);

	// --- Step 5: table and charts in tabs ----------------------------------------------
	auto tabs = st.tabs([":material/bar_chart: Charts", ":material/table: Data"]);
	with (tabs[0])
	{
		auto c = columns(2);
		c[0].subheader("Revenue over time");
		c[0].lineChart(view.groupBy("date")[["revenue"]].sum(), height: 280);
		c[1].subheader("Units by region");
		c[1].barChart(view.groupBy("region")[["units"]].sum(), height: 280);
	}
	with (tabs[1])
	{
		dataframe(view.sortValues("date", ascending: false), height: 320, hideIndex: true,
			columnConfig: ["date": ColumnConfig.date("Date", format: "DD.MM.YYYY"),
				"region": ColumnConfig.text("Region"), "product": ColumnConfig.text("Product"),
				"units": ColumnConfig.number("Units", format: "%,d"),
				"revenue": ColumnConfig.number("Revenue", format: "$%,.2f")],
			totals: ["date": "Total", "units": "sum", "revenue": "sum"]);
		// the CSV is built when the button is clicked, not on every run
		downloadButton("Download CSV", () => csvText(view), "sales.csv", "text/csv");
	}

	// --- Step 6: a form that adds a row --------------------------------------------------
	with (st.expander("Add a sale", icon: ":material/add:"))
	{
		auto f = form("add_sale", clearOnSubmit: true);
		auto day = f.dateInput("Date", Date(2024, 3, 31));
		auto region = f.selectbox("Region", ["North", "South", "East", "West"]);
		auto prod = f.selectbox("Product", ["Widget", "Gadget", "Gizmo"]);
		auto units = f.numberInput("Units", 10, minValue: 1);
		auto price = f.numberInput("Price", 12.5, minValue: 0, step: 0.5);
		if (f.formSubmitButton("Add", type: "primary"))
		{
			auto added = st.session.get!(Json[][])("added");
			added ~= [Json(day.toISOExtString), Json(region), Json(prod), Json(cast(long) units), Json(units * price)];
			st.session["added"] = added;
			st.toast(format("Added %d × %s", units, prod), icon: ":material/check_circle:");
			st.rerun();
		}
	}

	// --- Step 7: a live fragment that refreshes itself every 2 seconds -------------------
	st.fragment((St f) {
		auto ticks = st.session.get!int("ticks") + 1;
		st.session["ticks"] = ticks;
		f.metric("Live orders today", 40 + ticks, "+1");
	}, runEvery: 2);
}

mixin StreamlitMain!app;
