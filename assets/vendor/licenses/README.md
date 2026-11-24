# Third-party assets

Vendored into `assets/vendor/` and embedded into streamlitd binaries. Plotly, Leaflet and Swagger UI
are embedded only in apps built with their dub versions (`StreamlitdPlotly`, `StreamlitdMaps`,
`StreamlitdApiDocs`; see docs/configuration.md):

| Library | Version | License |
|---|---|---|
| marked | 12.0.2 | MIT (`marked-LICENSE.md`) |
| vega | 5.30.0 | BSD-3-Clause (`vega-LICENSE`) |
| vega-lite | 5.21.0 | BSD-3-Clause (`vega-lite-LICENSE`) |
| vega-embed | 6.26.0 | BSD-3-Clause (`vega-embed-LICENSE`) |
| plotly.js (dist-min) | 2.35.2 | MIT (`plotly-LICENSE`); only with `StreamlitdPlotly` |
| KaTeX | 0.16.11 | MIT (`../katex/LICENSE`) |
| Leaflet | 1.9.4 | BSD-2-Clause (`../leaflet/LICENSE`); only with `StreamlitdMaps` |
| highlight.js | 11.10.0 | BSD-3-Clause (`../hljs/LICENSE`) |
| swagger-ui-dist (`swagger-ui-bundle.js`, `swagger-ui.css`) | 5.17.14 | Apache-2.0 (`swagger-ui-LICENSE`, `swagger-ui-NOTICE`); only with `StreamlitdApiDocs` (see docs/api-endpoints.md) |
| Caveat (`assets/fonts/caveat.woff2`, weight 500, Latin + Cyrillic subset; design `notebook`) | google/fonts, main branch of 2026-11-24 (`tools/gen_fonts.py`) | SIL OFL 1.1 (`caveat-OFL.txt`) |
| Alegreya (`assets/fonts/alegreya.woff2`, weights 400–700, Latin + Cyrillic subset; designs `parchment`, `nature`) | google/fonts, main branch of 2026-11-24 (`tools/gen_fonts.py`) | SIL OFL 1.1 (`alegreya-OFL.txt`) |
| Russo One (`assets/fonts/russo-one.woff2`, Latin + Cyrillic subset; designs `cyberpunk`, `synthwave`) | google/fonts, main branch of 2026-11-24 (`tools/gen_fonts.py`) | SIL OFL 1.1 (`russoone-OFL.txt`) |
| Poiret One (`assets/fonts/poiret-one.woff2`, Latin + Cyrillic subset; design `artdeco`) | google/fonts, main branch of 2026-11-24 (`tools/gen_fonts.py`) | SIL OFL 1.1 (`poiretone-OFL.txt`) |
| Material Symbols, Rounded, weight 400 (`assets/icons/material/`, from `@material-symbols/svg-400`) | 0.49.0 | Apache-2.0 (`../../icons/material/LICENSE`); only the icons an app uses are embedded (docs/icons.md) |
