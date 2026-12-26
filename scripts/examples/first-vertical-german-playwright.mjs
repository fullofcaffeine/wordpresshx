// Open a post with a recipe card (examples/first-vertical) in the block editor
// of a German site and read the block's edit view (editor/CardEditor.hx) and
// that of the latest recipes block below it (editor/LatestRecipesEditor.hx),
// then open the recipe itself and read the panel of its fields.
// test-first-vertical.py has installed the plugin's German translation where
// language packs go, including the JSON files that `wp i18n make-json` wrote
// for the two editor scripts, and created the post with one card, of a recipe
// of 1 minute, and the latest recipes block. Expected values are written by hand from
// scripts/examples/recipe-cards-de_DE.po:
//
// - _n chooses the singular "Fertig in %1$d Minute" for one minute;
// - "Choose a recipe" is "Rezept <b>&</b> Karte wählen", which React prints as
//   text; the list's label "Recipe" is "Rezept", and the correction of the
//   cooking time is "Kochzeit in Minuten" and "Im Rezept speichern";
// - "Latest recipes: %1$d" is "Neueste <b>Rezepte</b>: %1$d", also printed as
//   text, and "Show one more" is "Eins mehr zeigen";
// - in the panel, "Recipe details" is "Angaben zum Rezept" and the Vegetarian
//   switch's label is "<b>Vegetarisch</b>", also printed as text.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

// The block's name: recipe-cards/card, or acme-kitchen/card for the build
// whose block is in another namespace than the plugin slug.
const [baseUrl, postId, blockName, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.match(postId, /^[1-9][0-9]*$/);
assert.match(blockName, /^[a-z][a-z0-9-]*\/card$/);
assert.ok(evidencePath, "evidence path is required");
const choose = "Rezept <b>&</b> Karte wählen";
const vegetarianLabel = "<b>Vegetarisch</b>";

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
const consoleErrors = [];
const pageErrors = [];
page.on("console", (entry) => {
  if (entry.type() === "error") consoleErrors.push(entry.text());
});
page.on("pageerror", (error) => pageErrors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
// WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
await page.locator("#user_login:focus").waitFor();
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

async function openEditor(id) {
  await page.goto(`${baseUrl}/wp-admin/post.php?post=${id}&action=edit`, { waitUntil: "domcontentloaded" });
  await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
  await page.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, blockName, { timeout: 60_000 });
  // The scripts' translations are set before they run: the edit view and the panel never show English.
  assert.equal(await page.evaluate(() => window.wp.i18n.__("Choose a recipe", "recipe-cards")), choose);
}

await openEditor(postId);
const canvas = page.frameLocator('iframe[name="editor-canvas"]');
await canvas.getByText("Fertig in 1 Minute", { exact: true }).waitFor({ state: "visible", timeout: 60_000 });
const list = canvas.getByRole("combobox", { name: "Rezept", exact: true });
await list.waitFor({ state: "visible" });
assert.deepEqual(
  await list.evaluate((element) => ({ first: element.options[0].textContent, markup: element.querySelector("b") !== null })),
  { first: choose, markup: false },
  "a translation's <b> reached the edit view as markup",
);

await canvas.getByRole("spinbutton", { name: "Kochzeit in Minuten", exact: true }).waitFor({ state: "visible" });
await canvas.getByRole("button", { name: "Im Rezept speichern", exact: true }).waitFor({ state: "visible" });
const recipe = await list.inputValue();

// The latest recipes block has its default, 3.
await canvas.getByText("Neueste <b>Rezepte</b>: 3", { exact: true }).waitFor({ state: "visible" });
await canvas.getByRole("button", { name: "Eins mehr zeigen", exact: true }).click();
await canvas.getByText("Neueste <b>Rezepte</b>: 4", { exact: true }).waitFor({ state: "visible" });

await openEditor(recipe);
const panel = page.getByRole("button", { name: "Angaben zum Rezept", exact: true });
await panel.waitFor({ state: "visible", timeout: 60_000 });
if ((await panel.getAttribute("aria-expanded")) === "false") await panel.click();
await page.getByRole("spinbutton", { name: "Kochzeit in Minuten", exact: true }).waitFor({ state: "visible" });
const vegetarian = page.getByRole("checkbox", { name: vegetarianLabel, exact: true });
assert.equal(await vegetarian.isChecked(), true, "the Vegetarian switch does not show the stored true");
const label = page.getByText(vegetarianLabel, { exact: true });
assert.deepEqual(
  await label.evaluate((element) => ({ tag: element.tagName, markup: element.querySelector("b") !== null })),
  { tag: "LABEL", markup: false },
  "a translation's <b> reached the switch's label as markup",
);

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleErrors, [], "editor logged console errors");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({ check: "wordpresshx-first-vertical-german-editor-v1", postId: Number(postId), blockName, editView: "german-escaped", outcome: "passed" })}\n`,
);
