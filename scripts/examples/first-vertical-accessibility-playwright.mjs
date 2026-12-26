// Use the blocks of Recipe Cards (examples/first-vertical) in the WordPress
// editor without a mouse, and read their public pages with axe-core
// (accessibility.mjs says with which rules).
//
// Each block is inserted from the paragraph below the title with WordPress's
// slash command. The Tab key then reaches every control of the edit view, in
// order, with its role and name and a visible focus; a control that is used
// keeps the focus, and the text that it changes is in a live region. The
// panel of a recipe's fields is read the same way, in the editor of the recipe
// that the card shows. Only the plugin's own markup is checked, not
// WordPress's editor. The arguments are the site and the evidence file.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

import { axeReports, axeViolations, expect, failsWhileBroken, tabThrough } from "./accessibility.mjs";

const [baseUrl, evidencePath] = process.argv.slice(2);
const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
const pageErrors = [];
page.on("pageerror", (error) => pageErrors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
// WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
await page.locator("#user_login:focus").waitFor();
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

/** Opens a new post and inserts the block with the keyboard; gives the editor canvas's frame. */
async function insert(title, search, name) {
  await page.goto(`${baseUrl}/wp-admin/post-new.php`, { waitUntil: "domcontentloaded" });
  await page.waitForFunction((block) => window.wp?.blocks?.getBlockType(block) !== undefined, name, { timeout: 120_000 });
  // Typed letters can get lost while the editor still loads. It is ready when it has a post and shows its own buttons.
  await page.waitForFunction(() => Number.isInteger(window.wp.data.select("core/editor").getCurrentPostId()), undefined, { timeout: 60_000 });
  await page.getByRole("button", { name: "Settings", exact: true }).waitFor({ state: "visible", timeout: 60_000 });
  const canvas = page.frameLocator('iframe[name="editor-canvas"]');
  await canvas.getByRole("textbox", { name: "Add title" }).focus();
  await page.keyboard.type(title);
  await page.keyboard.press("Enter");
  // The slash opens the list of blocks, and what follows filters it. In WordPress 7.2, letters that arrive before the
  // list is there can leave it as it was after the first word, so type them when it is, as a person does.
  await page.keyboard.type("/");
  await canvas.getByRole("option").first().waitFor({ state: "attached" });
  await page.keyboard.type(search);
  // WordPress puts a hidden copy of the list into the canvas, beside the text, for screen readers.
  try {
    await expect(canvas.getByRole("option", { name: search, exact: true })).toHaveAttribute("aria-selected", "true");
  } catch (error) {
    // What arrived of the typed text, what WordPress offers for it, and where the keyboard is.
    const start = (elements) => elements.map((element) => element.outerHTML.slice(0, 300));
    const seen = {
      typed: `/${search}`,
      paragraphs: await canvas.locator('[data-type="core/paragraph"]').allTextContents(),
      options: await canvas.getByRole("option").evaluateAll((options) => options.map((option) => `${option.textContent}: aria-selected ${option.getAttribute("aria-selected")}`)),
      focused: { page: await page.locator(":focus").evaluateAll(start), canvas: await canvas.locator(":focus").evaluateAll(start) },
    };
    console.error(JSON.stringify(seen, null, 2));
    throw error;
  }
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

const canvas = await insert("Plum cake and more", "Recipe card", "recipe-cards/card");
const CARD = ".wp-block-recipe-cards-card";
const choice = canvas.getByRole("combobox", { name: "Recipe" });
const says = canvas.locator(`${CARD} [aria-live="polite"]`);
await expect(choice).toBeVisible();
await expect(says).toHaveText("The card shows the recipe that you choose.");
// The list comes from the plugin's REST route after WordPress gave the new block the focus, so the focus is on the block.
await canvas.locator(CARD).focus();
await tabThrough(page, ['combobox "Recipe"'], { frame: canvas });
// The keyboard chooses by name. test-first-vertical.py and the editor script have added these recipes.
await page.keyboard.type("Plum");
await expect(says).toHaveText("Ready in 55 minutes");
await expect(choice).toBeFocused();
const recipe = await choice.inputValue();
// Then the keyboard corrects the recipe. The button keeps the focus while it saves, and the live region has the new time.
await tabThrough(page, ['spinbutton "Cooking time in minutes"'], { frame: canvas });
await page.keyboard.press("ArrowUp");
await tabThrough(page, ['button "Save in the recipe"'], { frame: canvas });
await page.keyboard.press("Enter");
await expect(says).toHaveText("Ready in 56 minutes");
await expect(canvas.getByRole("button", { name: "Save in the recipe" })).toBeFocused();

// Each check reports the fault that it is for.
const controls = async () => {
  await canvas.locator(CARD).focus();
  await tabThrough(page, ['combobox "Recipe"', 'spinbutton "Cooking time in minutes"', 'button "Save in the recipe"'], { frame: canvas });
};
await controls();
await failsWhileBroken(choice, "tabindex", "-1", 'not on combobox "Recipe"', controls);
const minutes = canvas.getByRole("spinbutton", { name: "Cooking time in minutes" });
// The list with its label, the sentence, the number field with its label, and the button: all that the card shows.
// axe names the number field's label by one of its classes, and WordPress releases give that label different ones.
const minutesLabel = canvas.locator(`${CARD} label[for="${await minutes.getAttribute("id")}"]`);
const labelClasses = undecided((await minutesLabel.getAttribute("class")).split(/\s+/).map((name) => `.${name}`));
const [NUMBER_LABEL] = undecided(["the label of the number field"]);
assert.deepEqual(
  (await axeViolations(canvas, CARD)).map((violation) => (labelClasses.includes(violation) ? NUMBER_LABEL : violation)),
  undecided([
    ".components-truncate",
    `#${await choice.getAttribute("id")}`,
    ".recipe-card-editor__time",
    "the label of the number field",
    `#${await minutes.getAttribute("id")}`,
    "button",
  ]),
);
await axeReports(canvas, CARD, "select-name", canvas.locator(`${CARD} label[for="${await choice.getAttribute("id")}"]`), "for", "nothing");

await publish();
const card = page.locator("article.recipe-card");
await expect(card.getByRole("heading", { name: "Plum cake", level: 2 })).toBeVisible();
await expect(card).toContainText("Ready in 56 minutes");
assert.deepEqual(await axeViolations(page, "article.recipe-card"), []);
await axeReports(page, "article.recipe-card", "color-contrast", card.locator(".recipe-card__time"), "style", "color: #aaa; background: #fff");

const latest = await insert("What we cooked", "Latest recipes", "recipe-cards/latest-recipes");
const LATEST = ".wp-block-recipe-cards-latest-recipes";
const count = latest.locator(`${LATEST} [aria-live="polite"]`);
await expect(count).toHaveText("Latest recipes: 3");
// The sentence is one text node, so a screen reader reads all of it when the number changes, not only "4".
assert.equal(await count.evaluate((element) => element.childNodes.length), 1);
await latest.locator(LATEST).focus();
await tabThrough(page, ['button "Show one more"'], { frame: latest });
await page.keyboard.press("Enter");
await expect(count).toHaveText("Latest recipes: 4");
await expect(latest.getByRole("button", { name: "Show one more" })).toBeFocused();
assert.deepEqual(await axeViolations(latest, LATEST), undecided(["p", "button"]));
await publish();
await expect(page.getByRole("heading", { name: "Latest recipes", level: 2 })).toBeVisible();
assert.deepEqual(await axeViolations(page, "section.latest-recipes"), []);

const dough = await insert("What goes in", "Ingredient", "recipe-cards/ingredient");
const INGREDIENT = ".wp-block-recipe-cards-ingredient";
await dough.locator(INGREDIENT).focus();
await tabThrough(page, ['textbox "Ingredient"'], { frame: dough });
await page.keyboard.type("flour");
await tabThrough(page, ['spinbutton "Weight in grams"'], { frame: dough });
await page.keyboard.type("250");
await expect(dough.locator(`${INGREDIENT} > p`)).toHaveText("250 g flour (9 oz)");
// Both fields with their labels, the help text, and the line: all that the block shows.
const name = await dough.getByRole("textbox", { name: "Ingredient" }).getAttribute("id");
const grams = await dough.getByRole("spinbutton", { name: "Weight in grams" }).getAttribute("id");
const block = await dough.locator(INGREDIENT).getAttribute("id");
assert.deepEqual(
  await axeViolations(dough, INGREDIENT),
  undecided([`label[for="${name}"]`, `#${name}`, `label[for="${grams}"]`, `#${grams}`, `#${grams}__help`, `#${block} > p`]),
);
await publish();
await expect(page.locator(INGREDIENT)).toHaveText("250 g flour (9 oz)");
assert.deepEqual(await axeViolations(page, INGREDIENT), []);

// The panel of the recipe's fields, in the settings sidebar of the recipe's editor.
await page.goto(`${baseUrl}/wp-admin/post.php?post=${recipe}&action=edit`, { waitUntil: "domcontentloaded" });
const toggle = page.getByRole("button", { name: "Recipe details", exact: true });
await toggle.waitFor({ state: "visible", timeout: 120_000 });
if ((await toggle.getAttribute("aria-expanded")) === "false") await toggle.click();
await toggle.focus();
await tabThrough(page, ['spinbutton "Cooking time in minutes"', 'spinbutton "Servings"', 'checkbox "Vegetarian"']);
await toggle.locator("xpath=ancestor::*[contains(@class, 'components-panel__body')][1]").evaluate((element) => element.setAttribute("data-recipe-panel", ""));
assert.deepEqual(await axeViolations(page, "[data-recipe-panel]"), []);

assert.deepEqual(pageErrors, []);
await browser.close();
fs.writeFileSync(evidencePath, `${JSON.stringify({ outcome: "passed" })}\n`);
