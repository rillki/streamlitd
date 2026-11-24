const { test } = require("@playwright/test");
const { open, rerun, expect, url } = require("./helpers");

const iconHrefs = (page) => page.locator("link[rel=icon]").evaluateAll((ls) => ls.map((l) => l.href));

test("default streamlitd favicon is served", async ({ page, request }) => {
  await open(page, "hello");
  // hello sets its own icon; the default links are in the served HTML
  const html = await (await request.get(url("widgets", "/"))).text();
  expect(html).toContain('href="_stcore/favicon.svg"');
  expect(html).toContain('href="_stcore/apple-touch-icon.png"');
  const svg = await request.get(url("widgets", "/_stcore/favicon.svg"));
  expect(svg.status()).toBe(200);
  expect(svg.headers()["content-type"]).toContain("image/svg+xml");
  expect(await svg.text()).toContain("<svg");
  const png = await request.get(url("widgets", "/_stcore/favicon-32.png"));
  expect(png.headers()["content-type"]).toContain("image/png");
  const touch = await request.get(url("widgets", "/_stcore/apple-touch-icon.png"));
  expect(touch.status()).toBe(200);
  const ico = await request.get(url("widgets", "/favicon.ico"));
  expect(ico.status()).toBe(200);
  expect(ico.headers()["content-type"]).toContain("image/x-icon");
});

test("an app without an icon keeps the default favicon", async ({ page }) => {
  await open(page, "widgets"); // sets a 🎛️ icon
  await open(page, "data");    // sets 📊
  await page.goto(url("prod", "/"));
  await page.waitForFunction(() => +(document.body.dataset.runs || 0) >= 1);
  await expect(page.locator("html")).toHaveAttribute("data-favicon", "default");
});

test("app-wide favicon from config.toml ([server] favicon)", async ({ page, request }) => {
  const ico = await request.get(url("prod", "/favicon.ico"));
  expect(ico.status()).toBe(200);
  expect(ico.headers()["content-type"]).toContain("image/svg+xml");
  expect(await ico.text()).toContain("#00c27c");
  // also at the server root, although the app lives under /app
  const root = await request.get(url("prod", "/").replace("/app/", "/favicon.ico"));
  expect(await root.text()).toContain("#00c27c");
  await page.goto(url("prod", "/"));
  await page.waitForFunction(() => +(document.body.dataset.runs || 0) >= 1);
  const hrefs = await iconHrefs(page);
  expect(hrefs.length).toBe(1);
  expect(hrefs[0]).toMatch(/\/app\/_stcore\/favicon$/);
});

test("setPageConfig(icon:) and multipage page icons", async ({ page, request }) => {
  await open(page, "hello"); // icon: icon!":material/waving_hand:"
  await expect(page.locator("html")).toHaveAttribute("data-favicon", "custom");
  const href = (await iconHrefs(page))[0];
  // a :material/...: icon is served by the app, in the color scheme's primary color
  expect(href).toMatch(/\/_stcore\/icon\/material\/waving_hand\.svg\?fill=%23[0-9a-f]{6}$/i);
  const svg = await request.get(href);
  expect(svg.status()).toBe(200);
  expect(svg.headers()["content-type"]).toContain("image/svg+xml");
  expect(await svg.text()).toMatch(/^<svg fill="#[0-9a-f]{6}" /i);
  // multipage without an app icon: the tab shows the current page's icon
  await open(page, "multipage", "/chat");
  expect((await iconHrefs(page))[0]).toContain("/material/chat.svg");
  await rerun(page, () => page.getByTestId("st-nav-link").filter({ hasText: "Settings" }).click());
  expect((await iconHrefs(page))[0]).toContain("/material/settings.svg");
  // an app-level icon wins over page icons
  await open(page, "hello");
  expect((await iconHrefs(page))[0]).toContain("/material/waving_hand.svg");
});
