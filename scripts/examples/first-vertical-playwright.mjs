// Insert the Recipe Cards block (examples/first-vertical) in the real
// WordPress editor through the block inserter, fill it in through its Haxe
// edit view, publish, and read the public page; then change the attributes in
// the editor, save, and read the page again. Expected values are written by
// hand:
//
// - Gutenberg stores a dynamic block as a self-closing comment with the
//   attributes that differ from their block.json defaults (dish "Untitled
//   dish", minutes 30, vegetarian false), in the attribute order of
//   RecipeAttributes.hx (getCommentAttributes); serializeAttributes writes &
//   as &;
// - RecipeCard.render (markup/RecipeCard.hx) writes the dish as esc_html text
//   and as the esc_attr value of data-dish, which write & as &amp;, the
//   minutes as Int text, and the Vegetarian tag only when vegetarian is true;
// - the plugin's the_title filter (Kitchen.labelRecipe) shows the post title
//   "Recipe: Lemon pancakes" as "Lemon pancakes (recipe)";
// - the editor's Undo and Redo buttons step through undo levels that
//   WordPress 7.0's block editor makes: consecutive changes to the same
//   attributes of one block share one level (isUpdatingSameBlockAttribute in
//   the @wordpress/block-editor reducer), so a dish typed key by key is one
//   level, and two clicks on "Add 5 minutes" in a row are one level.
//
// test-first-vertical.py turns on SCRIPT_DEBUG for this run, so WordPress
// loads the development build of React (wp-includes/js/dist/vendor/react.js),
// which reports React's warnings to the console. The console must stay clean
// for the whole run: no error and no warning. WordPress 7.0 itself logs
// neither in this run, so nothing is allowed.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { expect as playwrightExpect } from "@playwright/test";
import { chromium } from "playwright";

const [baseUrl, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.ok(evidencePath, "evidence path is required");
const blockName = "recipe-cards/recipe";
const latestName = "recipe-cards/latest-recipes";
// The latest recipes block on a new page: inserted with the default count,
// then "Show one more" once (3 + 1).
const latestContent = '<!-- wp:recipe-cards/latest-recipes {"count":4} /-->';

const postTitle = "Recipe: Lemon pancakes";
const labelledTitle = "Lemon pancakes (recipe)";
// The plugin's settings are at their defaults (test-first-vertical.py restores
// them): the cooking time is shown and each card ends with the default footer.
const footer = '<p class="recipe-card__footer">Cooked with Recipe Cards</p>';
// Inserted with the defaults, then: dish typed, "Add 5 minutes" once (30 + 5),
// and the Vegetarian switch (ToggleControl) turned on (false -> true).
const firstContent = '<!-- wp:recipe-cards/recipe {"dish":"Lemon pancakes","minutes":35,"vegetarian":true} /-->';
const firstCard =
  '<article class="recipe-card wp-block-recipe-cards-recipe" data-dish="Lemon pancakes"><h2 class="recipe-card__dish">Lemon pancakes</h2>' +
  '<p class="recipe-card__time">Ready in 35 minutes</p><p class="recipe-card__tag">Vegetarian</p>' + footer + '</article>';
// Then: a dish with an ampersand, "Add 5 minutes" twice more (35 + 10), and
// the Vegetarian switch turned off again (true -> false, the default, so the
// comment leaves it out).
const secondDish = "Lemon & ricotta pancakes";
const secondContent = '<!-- wp:recipe-cards/recipe {"dish":"Lemon \\u0026 ricotta pancakes","minutes":45} /-->';
const secondCard =
  '<article class="recipe-card wp-block-recipe-cards-recipe" data-dish="Lemon &amp; ricotta pancakes"><h2 class="recipe-card__dish">Lemon &amp; ricotta pancakes</h2>' +
  '<p class="recipe-card__time">Ready in 45 minutes</p>' + footer + '</article>';

// The locator assertions wait for the edit view to show a value; a loaded
// machine can take longer than their default 5 seconds.
const expect = playwrightExpect.configure({ timeout: 10_000 });

const browser = await chromium.launch({ headless: true });
const page = await browser.newPage({ viewport: { width: 1280, height: 900 } });
const consoleMessages = [];
const pageErrors = [];
page.on("console", (entry) => {
  if (entry.type() === "error" || entry.type() === "warning") {
    consoleMessages.push({ type: entry.type(), text: entry.text(), url: entry.location().url });
  }
});
page.on("pageerror", (error) => pageErrors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);

async function openEditor(path) {
  await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
  await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
  await page.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, blockName, { timeout: 60_000 });
  // The first visit opens the editor's welcome guide, which would cover the canvas.
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false));
  // A new page opens the theme's "Choose a pattern" modal, which would hide the block inserter.
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core", "enableChoosePatternModal", false));
  // SCRIPT_DEBUG is on: the editor runs React's development build, not react.min.js.
  const react = await page.evaluate(() =>
    [...document.scripts].map((script) => script.src && new URL(script.src).pathname).filter((path) => /\/vendor\/react(\.min)?\.js$/.test(path)),
  );
  assert.deepEqual(react, ["/wp-includes/js/dist/vendor/react.js"], "the editor does not run React's development build");
}

async function save(id, type = "posts") {
  await page.evaluate(() => window.wp.data.dispatch("core/editor").savePost());
  await page.waitForFunction(
    () => !window.wp.data.select("core/editor").isSavingPost() && !window.wp.data.select("core/editor").isEditedPostDirty(),
    undefined,
    { timeout: 60_000 },
  );
  return page.evaluate(async ({ postId, route }) => {
    const post = await window.wp.apiFetch({ path: `/wp/v2/${route}/${postId}?context=edit` });
    return { content: post.content.raw, link: post.link, status: post.status, title: post.title.raw };
  }, { postId: id, route: type });
}

/** The public page's HTML as WordPress sent it. */
async function frontEnd(link) {
  const response = await page.goto(link, { waitUntil: "domcontentloaded" });
  assert.equal(response?.status(), 200);
  return response.text();
}

function cards(html) {
  return html.match(/<article class="recipe-card[ "][\s\S]*?<\/article>/g) ?? [];
}

function attributes() {
  return page.evaluate(() =>
    window.wp.data
      .select("core/block-editor")
      .getBlocks()
      .map((block) => ({ name: block.name, isValid: block.isValid, attributes: block.attributes })),
  );
}

/**
 * Wait until the recipe card, the only block, has the attributes `expected`,
 * then check that its edit view shows them: the dish in the Dish field, the
 * minutes in the cooking time, and the flag in the Vegetarian switch.
 */
async function recipeShows(expected) {
  // After a timeout, the assertion below fails with the attributes the block has.
  await page
    .waitForFunction(
      (want) => {
        const attributes = window.wp.data.select("core/block-editor").getBlocks()[0]?.attributes;
        return attributes?.dish === want.dish && attributes.minutes === want.minutes && attributes.vegetarian === want.vegetarian;
      },
      expected,
      { timeout: 10_000 },
    )
    .catch(() => undefined);
  assert.deepEqual(await attributes(), [{ name: blockName, isValid: true, attributes: expected }]);
  await expect(canvas.getByLabel("Dish")).toHaveValue(expected.dish);
  await expect(canvas.getByText(`Ready in ${expected.minutes} minutes`, { exact: true })).toBeVisible();
  await expect(vegetarian).toBeChecked({ checked: expected.vegetarian });
}

function history() {
  return page.evaluate(() => ({
    undo: window.wp.data.select("core/editor").hasEditorUndo(),
    redo: window.wp.data.select("core/editor").hasEditorRedo(),
  }));
}

await openEditor("/wp-admin/post-new.php");
const canvas = page.frameLocator('iframe[name="editor-canvas"]');
// The switch is the checkbox that ToggleControl labels with its label prop.
const vegetarian = canvas.getByRole("checkbox", { name: "Vegetarian", exact: true });
await canvas.getByRole("textbox", { name: "Add title" }).fill(postTitle);

// Insert the block the way an author does: the inserter, a search, a click.
await page.getByRole("button", { name: "Block Inserter", exact: true }).click();
await page.getByRole("searchbox", { name: "Search" }).fill("Recipe card");
await page.getByRole("option", { name: "Recipe card" }).click();
const inserted = await attributes();
assert.deepEqual(inserted, [
  { name: blockName, isValid: true, attributes: { dish: "Untitled dish", minutes: 30, vegetarian: false } },
]);

await canvas.getByLabel("Dish").fill("Lemon pancakes");
await canvas.getByRole("button", { name: "Add 5 minutes" }).click();
// check() clicks the switch and fails unless it ends up checked.
assert.equal(await vegetarian.isChecked(), false, "the Vegetarian switch does not start off");
await vegetarian.check();
await page.waitForFunction(
  () => window.wp.data.select("core/block-editor").getBlocks()[0]?.attributes.vegetarian === true,
  null,
  { timeout: 10_000 },
);
const postId = await page.evaluate(() => {
  window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
  return window.wp.data.select("core/editor").getCurrentPostId();
});
const first = await save(postId);
assert.equal(first.status, "publish");
assert.equal(first.title, postTitle);
assert.equal(first.content, firstContent);
const firstPage = await frontEnd(first.link);
assert.ok(firstPage.includes(firstCard), `the public page lacks the server-rendered card: ${JSON.stringify(cards(firstPage))}`);
assert.ok(firstPage.includes(labelledTitle), "the public page does not show the title through the plugin's the_title filter");

// Reopen the post and change the attributes through the edit view: type a
// new dish key by key over the selected old one, add ten minutes, and turn the
// Vegetarian switch off.
await openEditor(`/wp-admin/post.php?post=${postId}&action=edit`);
const stored = { dish: "Lemon pancakes", minutes: 35, vegetarian: true };
const edited = { dish: secondDish, minutes: 45, vegetarian: false };
await recipeShows(stored);
assert.deepEqual(await history(), { undo: false, redo: false });
const dish = canvas.getByLabel("Dish");
await dish.selectText();
await dish.pressSequentially(secondDish);
await recipeShows({ ...stored, dish: secondDish });
await canvas.getByRole("button", { name: "Add 5 minutes" }).click();
await recipeShows({ ...stored, dish: secondDish, minutes: 40 });
await canvas.getByRole("button", { name: "Add 5 minutes" }).click();
await recipeShows({ ...stored, dish: secondDish, minutes: 45 });
await vegetarian.uncheck();
await recipeShows(edited);

// Undo the three levels with the editor's Undo button, newest first, then
// redo them with its Redo button. Each step changes one attribute back or
// forward, in the block and in the edit view, and leaves the others.
const undo = page.getByRole("button", { name: "Undo", exact: true });
const redo = page.getByRole("button", { name: "Redo", exact: true });
await undo.click();
await recipeShows({ dish: secondDish, minutes: 45, vegetarian: true });
await undo.click();
await recipeShows({ dish: secondDish, minutes: 35, vegetarian: true });
await undo.click();
await recipeShows(stored);
assert.deepEqual(await history(), { undo: false, redo: true }, "the edits made more than three undo levels");
await redo.click();
await recipeShows({ dish: secondDish, minutes: 35, vegetarian: true });
await redo.click();
await recipeShows({ dish: secondDish, minutes: 45, vegetarian: true });
await redo.click();
await recipeShows(edited);
assert.deepEqual(await history(), { undo: true, redo: false });

// Save the redone values and reload the editor: the post stores them, the
// block opens valid with them, and the public page shows them.
const second = await save(postId);
assert.equal(second.content, secondContent);
await openEditor(`/wp-admin/post.php?post=${postId}&action=edit`);
await recipeShows(edited);
assert.deepEqual(await history(), { undo: false, redo: false });
const secondPage = await frontEnd(second.link);
assert.ok(secondPage.includes(secondCard), `the public page did not follow the edited attributes: ${JSON.stringify(cards(secondPage))}`);
assert.equal(cards(secondPage).length, 1, "the public page shows more than one card");

// The latest recipes block, on a page so that the page is no blog post the block lists.
await openEditor("/wp-admin/post-new.php?post_type=page");
await canvas.getByRole("textbox", { name: "Add title" }).fill("Latest recipes in the editor");
await page.getByRole("button", { name: "Block Inserter", exact: true }).click();
await page.getByRole("searchbox", { name: "Search" }).fill("Latest recipes");
await page.getByRole("option", { name: "Latest recipes" }).click();
assert.deepEqual(await attributes(), [{ name: latestName, isValid: true, attributes: { count: 3 } }]);
await canvas.getByText("Latest recipes: 3").waitFor({ state: "visible" });
await canvas.getByRole("button", { name: "Show one more" }).click();
await canvas.getByText("Latest recipes: 4").waitFor({ state: "visible" });
const latestId = await page.evaluate(() => {
  window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
  return window.wp.data.select("core/editor").getCurrentPostId();
});
const latest = await save(latestId, "pages");
assert.equal(latest.status, "publish");
assert.equal(latest.content, latestContent);
const latestPage = await frontEnd(latest.link);
// The site has more than four published blog posts by now, so the block lists four.
assert.equal((latestPage.match(/<li class="latest-recipes__item">/g) ?? []).length, 4, "the public page does not list four recipes");

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-first-vertical-editor-v1",
    postId,
    link: second.link,
    firstContent: first.content,
    secondContent: second.content,
    latestContent: latest.content,
    outcome: "passed",
  })}\n`,
);
