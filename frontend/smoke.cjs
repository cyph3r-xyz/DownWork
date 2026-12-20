/* Browser smoke test against a running local instance with demo mode enabled. */
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
async function test() {
  const browser = await chromium.launch({ channel: "chrome" });
  try {
    const page = await browser.newPage({
      viewport: { width: 1280, height: 900 },
    });
    const errors = [];
    page.on("pageerror", (e) => errors.push(e.message));
    page.on("response", (r) => {
      if (r.status() >= 400) errors.push(r.url());
    });
    page.setDefaultTimeout(12000);
    await page.goto("http://localhost:5000");
    const button = (name, base = page) =>
      base.getByRole("button", { name, exact: true }).first().click();
    await page.waitForSelector(".hero");
    await page.waitForSelector(".card");
    await button("Next");
    await button("Prev");
    await page.locator(".search input").fill("React");
    await page.waitForSelector(".card");
    await page.setViewportSize({ width: 390, height: 844 });
    await button("Filters");
    await button("Clear all");
    await button("Show results");
    assert(await page.evaluate(() => document.body.scrollWidth <= innerWidth));
    await page.locator(".card").first().click();
    await page.waitForSelector(".dialog");
    await button("Close");
    await page.setViewportSize({ width: 1280, height: 900 });
    for (const role of ["Freelancer", "Client", "Administrator"]) {
      await button("Log in");
      await page.locator(".demo").filter({ hasText: role }).click();
      await page.waitForSelector(".stats");
      const workspace = page.locator(".workspace");
      const destinations = await workspace.locator("button").allTextContents();
      for (const p of destinations.filter(
        (x) =>
          !["Log out", "Dashboard", "Talent", "Jobs", "Services"].includes(x.trim()),
      )) {
        await button(p, workspace);
        await page.waitForSelector(
          ".results .card,.results .stats,.results .empty",
        );
        if (
          [
            "Inbox",
            "Proposals",
            "Offers",
            "Contracts",
            "Orders",
            "Disputes",
            "Reports",
          ].includes(p) &&
          (await page.locator(".record").count())
        ) {
          await button("Details");
          await page.waitForSelector(".dialog .loading", { state: "detached" });
          await button("Close");
        }
      }
      console.log(role, destinations.length - 1, "workspace links");
      await button("Log out", workspace);
      await page.waitForSelector(".hero");
    }
    for (const label of ["Hire talent", "Services"]) {
      await button(label);
      await page.waitForSelector(".card");
      await page.locator(".card").first().click();
      await page.waitForSelector(".dialog .loading", { state: "detached" });
      await button("Close");
    }
    assert.deepEqual(errors, []);
    console.log("Browser tests passed");
  } finally {
    await browser.close();
  }
}
test().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
