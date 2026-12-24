// Use the blocks of Recipe Cards (examples/first-vertical) in the WordPress
// editor without a mouse, and read their public pages with axe-core
// (accessibility.mjs says with which rules).
//
// Each block is inserted from the paragraph below the title with WordPress's
// slash command. The Tab key then reaches every control of the edit view, in
// order, with its role and name and a visible focus; a control that is used
// keeps the focus, and the text that it changes is in a live region. Only the
// blocks' own markup is checked, not WordPress's editor. The arguments are the
// site, which build it runs ("haxe", or "twin" for benchmarks/recipe-cards-php)
// and the evidence file.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, tabThrough } from "./accessibility.mjs";

const [baseUrl, build, evidencePath] = process.argv.slice(2);
const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
const pageErrors = [];
page.on("pageerror", (error) => pageErrors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

/** Opens a new post and inserts the block with the keyboard; gives the editor canvas's frame. */
async function insert(title, search, name) {
  await page.goto(`${baseUrl}/wp-admin/post-new.php`, { waitUntil: "domcontentloaded" });
  await page.waitForFunction((block) => window.wp?.blocks?.getBlockType(block) !== undefined, name, { timeout: 120_000 });
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false));
  const canvas = page.frameLocator('iframe[name="editor-canvas"]');
  await canvas.getByRole("textbox", { name: "Add title" }).focus();
  await page.keyboard.type(title);
  await page.keyboard.press("Enter");
  await page.keyboard.type(`/${search}`);
  // WordPress puts a hidden copy of the list into the canvas, beside the text, for screen readers.
  await expect(canvas.getByRole("option", { name: search, exact: true })).toHaveAttribute("aria-selected", "true");
  await page.keyboard.press("Enter");
  await page.waitForFunction((block) => window.wp.data.select("core/block-editor").getBlocks()[0]?.name === block, name);
  return page.frame({ name: "editor-canvas" });
}

// axe cannot read the background inside the editor's canvas. The blocks have no colors of their own there: they show
// WordPress's and the theme's.
const undecided = (elements) => elements.map((element) => `color-contrast (undecided): ${element}`);

/** Publishes the post and opens its public page. */
async function publish() {
  await page.evaluate(() => {
    window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
    return window.wp.data.dispatch("core/editor").savePost();
  });
  const link = await page.evaluate(() => window.wp.data.select("core/editor").getPermalink());
  await page.goto(link, { waitUntil: "load" });
}

const canvas = await insert("Plum cake", "Recipe card", "recipe-cards/recipe");
const CARD = ".wp-block-recipe-cards-recipe";
const dish = canvas.getByRole("textbox", { name: "Dish" });
const longer = canvas.getByRole("button", { name: "Add 5 minutes" });
const time = canvas.locator(`${CARD} [aria-live="polite"]`);
// WordPress puts the focus into the first field of an inserted block.
await expect(dish).toBeFocused();
await page.keyboard.press("ControlOrMeta+a");
await page.keyboard.type("Plum cake");
await tabThrough(page, ['button "Add 5 minutes"'], { frame: canvas });
await expect(time).toHaveText("Ready in 30 minutes");
await page.keyboard.press("Enter");
await expect(time).toHaveText("Ready in 35 minutes");
await expect(longer).toBeFocused();
await tabThrough(page, ['checkbox "Vegetarian"'], { frame: canvas });
await page.keyboard.press("Space");
await expect(canvas.getByRole("checkbox", { name: "Vegetarian" })).toBeChecked();
await tabThrough(page, ['button "Add 5 minutes"', 'textbox "Dish"'], { frame: canvas, key: "Shift+Tab" });

// The Haxe edit view takes the dish in a PlainText, the twin's in a TextControl, which has a visible label.
const cardElements =
  build === "twin"
    ? [".components-base-control__label", "#inspector-text-control-0", "p", "button", ".components-flex-item"]
    : ["textarea", "p", "button", "label"];

// Each check reports the fault that it is for.
const controls = async () => {
  await dish.focus();
  await tabThrough(page, ['button "Add 5 minutes"', 'checkbox "Vegetarian"'], { frame: canvas });
};
await controls();
await failsWhileBroken(longer, "tabindex", "-1", 'not on button "Add 5 minutes"', controls);
assert.deepEqual(await axeViolations(canvas, CARD), undecided(cardElements));
await axeReports(canvas, CARD, "label-content-name-mismatch", longer, "aria-label", "More time");

await publish();
const card = page.locator("article.recipe-card");
await expect(card.getByRole("heading", { name: "Plum cake", level: 2 })).toBeVisible();
await expect(card).toContainText("Ready in 35 minutes");
assert.deepEqual(await axeViolations(page, "article.recipe-card"), []);
await axeReports(page, "article.recipe-card", "color-contrast", card.locator(".recipe-card__time"), "style", "color: #aaa; background: #fff");

const latest = await insert("What we cooked", "Latest recipes", "recipe-cards/latest-recipes");
const LATEST = ".wp-block-recipe-cards-latest-recipes";
const count = latest.locator(`${LATEST} [aria-live="polite"]`);
await expect(count).toHaveText("Latest recipes: 3");
// The number is a text node of its own: without this, a screen reader may say only "4".
await expect(count).toHaveAttribute("aria-atomic", "true");
await latest.locator(LATEST).focus();
await tabThrough(page, ['button "Show one more"'], { frame: latest });
await page.keyboard.press("Enter");
await expect(count).toHaveText("Latest recipes: 4");
await expect(latest.getByRole("button", { name: "Show one more" })).toBeFocused();
assert.deepEqual(await axeViolations(latest, LATEST), undecided(["p", "button"]));
await publish();
await expect(page.getByRole("heading", { name: "Latest recipes", level: 2 })).toBeVisible();
assert.deepEqual(await axeViolations(page, "section.latest-recipes"), []);

assert.deepEqual(pageErrors, []);
await browser.close();
fs.writeFileSync(evidencePath, `${JSON.stringify({ outcome: "passed" })}\n`);
