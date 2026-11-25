// A small label: st.customElement("badge", {"text": "beta", "tone": "primary"}). Display only.
// Its classes are prefixed ("acme-"): element CSS applies to the whole page, and streamlitd's own
// st.badge already uses .badge.
StreamlitD.registerElement("badge", {
  render(box, el, api) {
    const span = document.createElement("span");
    box.appendChild(span);
    const draw = (e) => {
      span.className = "acme-badge acme-badge-" + ((e.props && e.props.tone) || "primary");
      span.innerHTML = api.markdown((e.props && e.props.text) || "");   // inline Markdown, as in labels
    };
    draw(el);
    return { update: draw };
  },
});
