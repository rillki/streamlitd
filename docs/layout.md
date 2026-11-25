# Layout

Every layout call returns a new `St` (or an array of them) that draws into the container.
Use the returned object directly, or with `with`:

<!-- wrap -->
```d
auto left = st.columns(2)[0];
left.write("via the object");
with (st.container(border: true))
    write("via with");
```

## Sidebar

<!-- wrap -->
```d
st.sidebar.title("Filters");
with (st.sidebar)
{
    auto year = selectbox("Year", ["2023", "2024"]);
    write("Selected", year);
}
```

The sidebar appears as soon as something is drawn into it. Users can collapse it, and
`setPageConfig(initialSidebarState: "collapsed")` starts it collapsed.

## Columns

<!-- wrap -->
```d
auto c = st.columns(3);                                         // equal widths
c[0].metric("Temperature", "70 °F", "1.2 °F");
auto w = st.columns([2.0, 1], gap: "large", verticalAlignment: "center", border: true);
w[0].write("twice as wide");
```

On narrow screens (phones), columns stack vertically.

## Tabs, expanders, containers, popovers

<!-- wrap -->
```d
auto t = st.tabs(["Chart", "Data"]);
t[0].write("first tab");
t[1].write("second tab");

with (st.expander("Show details", expanded: false))
    write("hidden until opened");

auto box = st.container(border: true, height: 200);  // height > 0: scrollable
box.write("inside a bordered, scrollable container");

with (st.popover("Settings"))
    checkbox("Advanced mode");
```

Tabs keep their selection across reruns, and expanders keep their open/closed state.

![tabs, expander, container](images/layout.png)

## Placeholders: `st.empty`

`st.empty()` reserves one slot. Every call on it **replaces** the content, which is handy for
progress messages:

<!-- wrap -->
```d
auto slot = st.empty();
slot.info("Loading...");
st.sleep(0.5);
slot.success("Done");          // replaces the info box
```

## Forms

<!-- wrap -->
```d
auto f = st.form("order", clearOnSubmit: true, border: true);
auto item = f.selectbox("Item", ["Coffee", "Tea"]);
auto qty = f.numberInput("Quantity", 1, minValue: 1);
if (f.formSubmitButton("Order", type: "primary"))
    st.success("Ordered " ~ item);
```

Widgets in a form do not rerun the app until the submit button is pressed. See
[Core concepts](concepts.md#forms).

![a form](images/forms.png)

## Dialogs

A dialog is a modal window. It usually opens from a button and runs as a fragment, so its widgets
rerun only the dialog:

<!-- wrap -->
```d
if (st.button("Edit profile"))
    st.dialog("Edit profile", (St d) {
        auto name = d.textInput("Display name", st.session.get!string("name", "Ann"));
        if (d.button("Save", type: "primary"))
        {
            st.session["name"] = name;
            st.rerun();               // a full rerun closes the dialog
        }
    }, width: "small");
```

- The user can close it with ×, Escape or a click outside (`dismissible: false` prevents that).
- A dialog stays open while its own widgets are used, and closes on the next full rerun in which
  it isn't opened again.

**Dialogs opened from session state.** A dialog that should stay open across full reruns (an
editor opened by a click in a table, say) is drawn while a session value is set. Pass that key as
`openKey:`. The dialog shows while `st.session[openKey]` is set (to anything but `false` or null,
e.g. the id of the record being edited). × and Esc remove the key, and `d.closeDialog()` closes the
dialog from its body (it removes the key and reruns the app):

<!-- wrap -->
```d
if (st.button("Edit"))
    st.session["editing"] = 42;   // the task being edited
st.dialog("Edit task", (St d) {
    auto title = d.textInput("Title");
    if (d.button("Save", type: "primary"))
    {
        // save task st.session.get!int("editing") ...
        d.closeDialog();
    }
}, openKey: "editing");
```

`onDismiss:` runs a callback when the user closes the dialog with ×, Esc or a click outside, for
other cleanup. Without `openKey`, a dialog opened by
`if (st.session.get!bool("editing")) st.dialog(...)` needs it to clear the value, or the next full
rerun opens the dialog again: `onDismiss: { st.session.remove("editing"); }`.

**A dialog from a dialog (streamlitd only).** `st.dialog` called while a dialog's body runs opens
a second dialog on top of it:

<!-- wrap -->
```d
if (st.button("Delivery"))
    st.session["open"] = true;
st.dialog("Delivery", (St d) {
    if (d.button("Change date"))
        st.session["editing"] = true;
    d.dialog("Change date", (St e) {
        auto when = e.dateInput("New date");
        if (e.button("Save"))
            e.closeDialog();   // closes this one; "Delivery" stays open
    }, openKey: "editing");
}, openKey: "open", onDismiss: { st.session.remove("editing"); });
```

- Esc, × and a click outside close only the dialog on top; the one below keeps its state.
- Each dialog reruns on its own when its widgets change, so Python's workaround (closing one dialog,
  setting a flag and opening the other on the next run) is not needed.
- A dialog's body may rerun on its own long after the run that drew it. Don't let it use a
  `foreach` variable: D closures share it, so by then it names the last item. Open the dialog from
  a function that takes the item as a parameter (see the [examples guide](examples.md#pitfalls)).

![dialog](images/dialog.png)

## Status containers

<!-- wrap -->
```d
auto s = st.status("Downloading data...", expanded: true);
s.write("Fetched 3 files");
s.update(label: "Done", state: "complete", expanded: 0);   // states: running, complete, error
```

`StatusContainer` behaves like a container (`s.write`, `with (s) { ... }`) and adds `update`.

## Fragments

`st.fragment((St f) { ... }, runEvery: seconds)` draws a part of the page that reruns
independently. See [Core concepts → Fragments](concepts.md#fragments), and
[Updates driven by events](concepts.md#updates-driven-by-events) for `refreshWhen`, `refreshOn` /
`refreshFragments(topic)` and `FragmentRef.refresh()`.

![fragments, status and newer widgets](images/fragments.png)

## Chat layout

<!-- wrap -->
```d
foreach (m; st.session.get!(string[][])("history"))
    st.chatMessage(m[0]).markdown(m[1]);
if (auto prompt = st.chatInput("Ask something"))
{
    st.chatMessage("user").markdown(prompt);
    st.chatMessage("assistant").markdown("Echo: " ~ prompt);
    st.session["history"] = st.session.get!(string[][])("history") ~ [["user", prompt], ["assistant", "Echo: " ~ prompt]];
}
```

A `chatInput` called on the main area is pinned to the bottom of the page. The names `"user"` and
`"assistant"` get default avatars; pass `avatar:` an icon (`":material/support_agent:"`), an emoji or an image file for your own.

![chat](images/chat-dark.png)
