// Open a Recipe Cards post in the block editor of a German site and read the
// block's edit view (examples/first-vertical, editor/RecipeEditor.hx, or the
// twin's index.js). test-first-vertical.py has installed the plugin's German
// translation where language packs go, including the JSON file that
// `wp i18n make-json` wrote for the editor script, and created the post with
// one card of 1 minute, vegetarian. Expected values are written by hand from
// scripts/examples/recipe-cards-de_DE.po:
//
// - _n chooses the singular "Fertig in %1$d Minute" for one minute;
// - "Add 5 minutes" is "<b>5</b> Minuten & mehr", which React prints as text,
//   so the button holds no <b> element;
// - the Vegetarian switch's label is "<b>Vegetarisch</b>", also printed as
//   text, and the switch is on; the dish field is "Gericht".
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

// The block's name: recipe-cards/recipe, or acme-kitchen/recipe for the build
// whose block is in another namespace than the plugin slug.
const [baseUrl, postId, blockName, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.match(postId, /^[1-9][0-9]*$/);
assert.match(blockName, /^[a-z][a-z0-9-]*\/recipe$/);
assert.ok(evidencePath, "evidence path is required");
const longer = "<b>5</b> Minuten & mehr";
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
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

await page.goto(`${baseUrl}/wp-admin/post.php?post=${postId}&action=edit`, { waitUntil: "domcontentloaded" });
await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
await page.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, blockName, { timeout: 60_000 });
await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false));
// The script's translations are set before it runs: the edit view never shows English.
assert.equal(await page.evaluate(() => window.wp.i18n.__("Vegetarian", "recipe-cards")), vegetarianLabel);

const canvas = page.frameLocator('iframe[name="editor-canvas"]');
await canvas.getByText("Fertig in 1 Minute", { exact: true }).waitFor({ state: "visible", timeout: 60_000 });
const vegetarian = canvas.getByRole("checkbox", { name: vegetarianLabel, exact: true });
await vegetarian.waitFor({ state: "visible" });
assert.equal(await vegetarian.isChecked(), true, "the Vegetarian switch does not show the stored true");
const label = canvas.getByText(vegetarianLabel, { exact: true });
assert.deepEqual(
  await label.evaluate((element) => ({ tag: element.tagName, markup: element.querySelector("b") !== null })),
  { tag: "LABEL", markup: false },
  "a translation's <b> reached the switch's label as markup",
);
await canvas.getByRole("textbox", { name: "Gericht" }).waitFor({ state: "visible" });
const button = canvas.getByRole("button", { name: longer });
await button.waitFor({ state: "visible" });
assert.deepEqual(
  await button.evaluate((element) => ({ text: element.textContent, markup: element.querySelector("b") !== null })),
  { text: longer, markup: false },
  "a translation's <b> reached the edit view as markup",
);

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleErrors, [], "editor logged console errors");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({ check: "wordpresshx-first-vertical-german-editor-v1", postId: Number(postId), blockName, editView: "german-escaped", outcome: "passed" })}\n`,
);
