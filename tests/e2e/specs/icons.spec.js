// SVG icons (":material/name:"): rendered with a mask in the text color, served by the app,
// in Markdown labels, navigation, the header and built-in elements; unknown icons are 404.
const { test } = require("@playwright/test");
const { open, rerun, expect, url, pick } = require("./helpers");

// the icon's mask URL as the browser resolved it, and its colors
const iconInfo = (loc) => loc.evaluate((e) => {
  const cs = getComputedStyle(e);
  const m = /url\("?([^")]+)"?\)/.exec(cs.webkitMaskImage || cs.maskImage || "");
  return { src: m ? m[1] : null, bg: cs.backgroundColor, color: cs.color, w: e.getBoundingClientRect().width };
});

test("Markdown labels, buttons and expanders show icons in the text color", async ({ page, request }) => {
  await open(page, "tutorial");
  // st.tabs([":material/bar_chart: Charts", ...]): the icon comes from the label's Markdown
  const tab = page.getByRole("tab", { name: "Charts" });
  const ic = tab.locator('.sd-icon[data-icon="material/bar_chart"]');
  await expect(ic).toHaveCount(1);
  const info = await iconInfo(ic);
  expect(info.bg).toBe(info.color); // drawn in currentColor, so it follows the design and mode
  expect(info.w).toBeGreaterThan(8);
  const r = await request.get(info.src);
  expect(r.status()).toBe(200);
  expect(r.headers()["content-type"]).toContain("image/svg+xml");
  expect(await r.text()).toMatch(/^<svg [^>]*viewBox="0 -960 960 960"><path d="M/);
  // st.expander("Add a sale", icon: ":material/add:")
  await expect(page.getByTestId("st-expander").locator('summary .sd-icon[data-icon="material/add"]')).toHaveCount(1);
  // the icon is decoration: the accessible name stays the text
  await expect(page.getByRole("tab", { name: "Charts", exact: true })).toHaveCount(1);
});

test("navigation, the header buttons and the date picker use the served icons", async ({ page, request }) => {
  await open(page, "multipage");
  const nav = page.getByTestId("st-nav-link").first();
  await expect(nav.locator(".sd-icon")).toHaveCount(1);
  // the header buttons are in the page's HTML: their URLs must resolve against the page, not the stylesheet
  for (const id of ["#stRerun", "#stSettings"]) {
    const src = (await iconInfo(page.locator(id + " .sd-icon"))).src;
    expect(src).toMatch(/\/_stcore\/icon\/material\/(refresh|settings)\.svg$/);
    expect((await request.get(src)).status()).toBe(200);
  }
  await open(page, "widgets");
  const pickers = page.locator(".st-picker-btn .sd-icon");
  expect(await pickers.count()).toBeGreaterThan(0);
  expect((await request.get((await iconInfo(pickers.first())).src)).status()).toBe(200);
});

test("only compiled-in icons are served; names are checked", async ({ request }) => {
  // built in, and named with icon! by an app
  expect((await request.get(url("hello", "/_stcore/icon/material/home.svg"))).status()).toBe(200);
  expect((await request.get(url("hello", "/_stcore/icon/material/waving_hand.svg"))).status()).toBe(200);
  // a real Material Symbol that no app names: not in the binary
  expect((await request.get(url("hello", "/_stcore/icon/material/hourglass_empty.svg"))).status()).toBe(404);
  expect((await request.get(url("hello", "/_stcore/icon/material/home"))).status()).toBe(404);
  expect((await request.get(url("hello", "/_stcore/icon/material/..%2Fhome.svg"))).status()).toBe(404);
  // ?fill= takes a color only
  const bad = await request.get(url("hello", "/_stcore/icon/material/home.svg?fill=red%22%20onload%3D%22x"));
  expect(await bad.text()).toMatch(/^<svg xmlns=/);
  const ok = await request.get(url("hello", "/_stcore/icon/material/home.svg?fill=%23123abc"));
  expect(await ok.text()).toMatch(/^<svg fill="#123abc" /);
});

test("feedback thumbs and faces are icons", async ({ page }) => {
  await open(page, "fragments");
  const thumbs = page.locator(".fb-thumbs .choice");
  await expect(thumbs).toHaveCount(2);
  await expect(thumbs.nth(1).locator('.sd-icon[data-icon="material/thumb_up"]')).toHaveCount(1);
});

test("an icon favicon follows the color scheme", async ({ page }) => {
  await open(page, "themes"); // icon: ":material/palette:"
  const fav = () => page.locator("link[rel=icon]").first().getAttribute("href");
  await expect.poll(fav).toMatch(/\/material\/palette\.svg\?fill=%23ff4b4b$/i);
  await rerun(page, () => pick(page, page.getByTestId("st-sidebar").getByLabel("Color scheme"), "ocean"));
  await expect.poll(fav).toMatch(/\/material\/palette\.svg\?fill=%230068c9$/i);
});
