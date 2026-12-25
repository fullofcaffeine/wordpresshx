// Take one group of the README's pictures of the running site.
//
//   node capture.mjs <stage> <published post> <draft post> <output folder>
//
// The pictures show WordPress and the plugins as they are. The one thing drawn
// by this script is the mouse pointer of the animation, which a headless
// browser does not paint: it is drawn at the place of Playwright's own mouse.
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [stage, postId, draftId, out] = process.argv.slice(2);
const site = "http://localhost";
const browser = await chromium.launch({ headless: true });

async function open(width, height) {
  const context = await browser.newContext({
    viewport: { width, height },
    deviceScaleFactor: 2,
    colorScheme: "light",
    locale: "en-US",
  });
  return context.newPage();
}

async function login(page, path) {
  await page.goto(`${site}/wp-login.php?redirect_to=${encodeURIComponent(site + path)}`, { waitUntil: "domcontentloaded" });
  await page.locator("#user_login").fill("wordpresshx_admin");
  await page.locator("#user_pass").fill("wordpresshx-test-only");
  await Promise.all([page.waitForURL((url) => url.pathname.startsWith("/wp-admin/"), { waitUntil: "domcontentloaded", timeout: 120_000 }), page.locator("#wp-submit").click()]);
}

const settle = (page, ms = 700) => page.waitForTimeout(ms);
const shot = (page, name, options = {}) => page.screenshot({ path: `${out}/${name}.png`, ...options });

async function editor(page, id) {
  await login(page, `/wp-admin/post.php?post=${id}&action=edit`);
  await page.locator(".interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
  const canvas = page.frameLocator('iframe[name="editor-canvas"]');
  await canvas.getByRole("textbox", { name: "Add title" }).waitFor({ state: "visible", timeout: 60_000 });
  await page.evaluate(() => {
    window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false);
    // The user's "Top toolbar" option: the block toolbar covers no text.
    window.wp.data.dispatch("core/preferences").set("core", "fixedToolbar", true);
    // No autosave in the middle of a picture.
    window.wp.data.dispatch("core/editor").updateEditorSettings({ autosaveInterval: 3600 });
  });
  await settle(page, 2500);
  console.log("back button", await page.locator(".editor-header__back-button").innerHTML().catch(() => "none"));
  return canvas;
}

const sidebar = (page, name) =>
  page.evaluate((area) => {
    const { enableComplementaryArea, disableComplementaryArea } = window.wp.data.dispatch("core/interface");
    if (area) enableComplementaryArea("core", area);
    else disableComplementaryArea("core");
  }, name);

const stages = {
  async settings() {
    const path = "/wp-admin/options-general.php?page=recipe-cards";
    const page = await open(980, 408);
    await login(page, path);
    await page.getByLabel("Card footer").fill("From the Lemon Table kitchen");
    await page.getByLabel("Show cooking time").check();
    await Promise.all([page.waitForURL(/settings-updated/), page.getByRole("button", { name: "Save Changes" }).click()]);
    await page.goto(site + path, { waitUntil: "load" });
    await settle(page);
    await shot(page, "settings");
  },

  async card(layout) {
    const page = await open(1040, 700);
    await editor(page, postId);
    const valid = await page.evaluate(() => {
      const { getBlocks, getBlocksByName } = window.wp.data.select("core/block-editor");
      window.wp.data.dispatch("core/block-editor").selectBlock(getBlocksByName("recipe-cards/recipe")[0]);
      return getBlocks().map((block) => block.isValid);
    });
    console.log("blocks valid", JSON.stringify(valid));
    await sidebar(page, "edit-post/block");
    await page.mouse.move(2, 400);
    await settle(page);
    await shot(page, `editor-${layout}`);

    const visitor = await open(960, 900);
    await visitor.goto(`${site}/?p=${postId}`, { waitUntil: "load" });
    await settle(visitor);
    await shot(visitor, `public-${layout}-full`, { fullPage: true });
    // To just above the next heading.
    const next = await visitor.getByRole("heading", { name: "Ingredients" }).boundingBox();
    await shot(visitor, `public-${layout}`, { clip: { x: 0, y: 0, width: 960, height: Math.floor(next.y) - 2 } });
  },

  async sidebarExample(menuItem, testId, name, act) {
    const page = await open(1040, 1010);
    await editor(page, postId);
    await page.getByRole("button", { name: "Options", exact: true }).first().click();
    await page.getByRole("menuitemcheckbox", { name: menuItem }).click();
    const panel = page.getByTestId(testId);
    await panel.waitFor({ state: "visible" });
    await act(panel);
    await page.mouse.move(2, 400);
    await page.evaluate(() => document.activeElement.blur());
    await settle(page, 1200);
    const size = await panel.boundingBox();
    await shot(page, name, { clip: { x: 0, y: 0, width: 1040, height: Math.min(1010, Math.ceil(size.y + size.height)) } });
    // The sidebar alone, with its title bar.
    await shot(page, `${name}-panel`, { clip: { x: size.x, y: 64, width: size.width, height: Math.min(1010, Math.ceil(size.y + size.height)) - 64 } });
  },

  async theme() {
    const page = await open(900, 700);
    await page.goto(site, { waitUntil: "load" });
    await settle(page);
    await shot(page, "theme-front");
    await page.goto(`${site}/?p=${postId}`, { waitUntil: "load" });
    await settle(page);
    await shot(page, "theme-post-full", { fullPage: true });
  },

  async animation() {
    const width = 960;
    const height = 640;
    const page = await open(width, height);
    const canvas = await editor(page, draftId);
    await sidebar(page, null);
    fs.mkdirSync(`${out}/frames`, { recursive: true });
    await page.evaluate(() => {
      const pointer = document.createElement("div");
      pointer.id = "picture-pointer";
      pointer.style.cssText = "position:fixed;left:0;top:0;width:24px;height:24px;z-index:2147483647;pointer-events:none;transform-origin:3px 2px";
      pointer.innerHTML =
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M3 2v17.2l4.6-4.4 2.9 6.7 3-1.3-2.9-6.6h6.3z" fill="#111" stroke="#fff" stroke-width="1.5" stroke-linejoin="round"/></svg>';
      document.body.append(pointer);
    });

    const timeline = [];
    async function frame(ms, wait = 0) {
      if (wait) await page.waitForTimeout(wait);
      const file = `${String(timeline.length).padStart(4, "0")}.png`;
      await page.screenshot({ path: `${out}/frames/${file}` });
      timeline.push({ file, ms });
    }
    const at = { x: 880, y: 250 };
    async function place(pressed = false) {
      await page.mouse.move(at.x, at.y);
      await page.evaluate(
        ({ x, y, scale }) => {
          document.getElementById("picture-pointer").style.transform = `translate(${x - 3}px, ${y - 2}px) scale(${scale})`;
        },
        { ...at, scale: pressed ? 0.85 : 1 },
      );
    }
    async function moveTo(locator, fx, ms) {
      const box = await locator.boundingBox();
      const from = { ...at };
      const to = { x: box.x + (typeof fx === "function" ? fx(box) : box.width * fx), y: box.y + box.height / 2 };
      const steps = Math.round(ms / 40);
      for (let step = 1; step <= steps; step += 1) {
        const t = step / steps;
        const eased = t < 0.5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2;
        at.x = from.x + (to.x - from.x) * eased;
        at.y = from.y + (to.y - from.y) * eased;
        await place();
        await frame(40);
      }
    }
    async function click(count = 1) {
      await place(true);
      await frame(80);
      await page.mouse.click(at.x, at.y, { clickCount: count });
      await place();
    }
    async function type(text, ms) {
      for (const key of text) {
        await page.keyboard.type(key);
        await frame(ms, 60);
      }
    }

    // The empty paragraph between the introduction and the ingredients.
    const empty = canvas.locator('[data-type="core/paragraph"]').nth(1);
    await empty.waitFor({ state: "visible" });
    await place();
    await settle(page);
    await frame(900);
    await moveTo(empty, 0.2, 560);
    await click();
    await frame(240, 500);
    await type("/recipe", 80);
    const option = page.getByRole("option", { name: "Recipe card" });
    await option.waitFor({ state: "visible" });
    await frame(440, 600);
    await moveTo(option, 0.5, 400);
    await click();
    const dish = canvas.getByLabel("Dish");
    await dish.waitFor({ state: "visible" });
    await frame(600, 900);
    await moveTo(dish, () => 60, 400);
    await click(3);
    await frame(280, 400);
    await type("Lemon ricotta pancakes", 64);
    await frame(280, 200);
    const longer = canvas.getByRole("button", { name: "Add 5 minutes" });
    await moveTo(longer, 0.5, 440);
    await click();
    await canvas.getByText("Ready in 35 minutes").waitFor({ state: "visible" });
    await frame(640, 300);
    await moveTo(canvas.locator(".recipe-card-editor__vegetarian .components-form-toggle"), 0.5, 440);
    await click();
    await frame(240, 600);
    await moveTo(canvas.getByText("Ready in 35 minutes"), 0.75, 400);
    await frame(1700, 300);
    fs.writeFileSync(`${out}/frames/timeline.json`, JSON.stringify(timeline));
    console.log("animation", timeline.length, "frames,", timeline.reduce((sum, item) => sum + item.ms, 0), "ms");
  },
};

const runs = {
  settings: () => stages.settings(),
  "card-plain": () => stages.card("plain"),
  "card-group": () => stages.card("group"),
  animation: () => stages.animation(),
  theme: () => stages.theme(),
  "todo-readiness": () =>
    stages.sidebarExample("Todo Studio readiness", "wphx-readiness-sidebar", "editor-sidebar", async (panel) => {
      await panel.getByRole("checkbox", { name: "Require editorial review" }).check();
      await panel.getByRole("button", { name: "Change pace" }).click();
    }),
  "todo-lab": () =>
    stages.sidebarExample("Todo data-store lab", "wphx-todo-data-sidebar", "data-store", async (panel) => {
      await panel.getByRole("button", { name: "Complete Invite an editorial review" }).click();
      await panel.getByRole("checkbox", { name: "Require editorial review" }).check();
    }),
};

try {
  await runs[stage]();
} catch (error) {
  // What the browser showed when it went wrong.
  for (const [index, page] of browser.contexts().flatMap((context) => context.pages()).entries()) {
    await page.screenshot({ path: `${out}/failed-${stage}-${index}.png` }).catch(() => undefined);
  }
  throw error;
} finally {
  await browser.close();
}
