// A star-rating widget: st.customWidget!int("rating", label, default, props: {"max": 5}).
StreamlitD.registerElement("rating", {
  render(box, el, api) {
    box.appendChild(api.label());                    // the standard widget label (help, labelVisibility)
    const row = document.createElement("div");
    row.className = "rating";
    row.setAttribute("role", "radiogroup");
    row.setAttribute("aria-label", el.label);
    box.appendChild(row);
    let stars = [];
    let value = el.value;                            // the current value from the server

    function build() {
      const max = (el.props && el.props.max) || 5;   // props: the JSON object given in D
      row.replaceChildren();
      stars = [];
      for (let i = 1; i <= max; i++) {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "rating-star";
        b.textContent = "★";
        b.setAttribute("role", "radio");
        b.setAttribute("aria-label", i + " of " + max);
        // draw the new value at once, then send it: the app reruns (in a form: on submit)
        b.addEventListener("click", () => { value = i; draw(); api.setValue(i); });
        row.appendChild(b);
        stars.push(b);
      }
      draw();
    }
    function draw() {
      stars.forEach((b, i) => {
        b.classList.toggle("on", i < value);
        b.setAttribute("aria-checked", String(i + 1 === value));
        b.disabled = !!el.disabled;
      });
    }
    build();
    return {
      // each run that draws it again: the element as the server sent it now (same node, so focus
      // stays); the label made by api.label() is redrawn for you
      update(e) {
        const rebuild = JSON.stringify(e.props) !== JSON.stringify(el.props);
        el = e;
        value = e.value;
        row.setAttribute("aria-label", e.label);
        if (rebuild) build(); else draw();
      },
    };
  },
});
