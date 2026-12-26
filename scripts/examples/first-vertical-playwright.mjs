// Write a recipe with Recipe Cards (examples/first-vertical) in the real
// WordPress editor, put its card into a post, and read the public pages; then
// change the recipe, and choose another one for the card. Expected values are
// written by hand:
//
// - the title field asks for the "Name of the dish" (Kitchen.askForDish), the
//   panel "Recipe details" has a control for each field of Recipe.hx, with its
//   default (30, 4, off), and WordPress stores each value under the key
//   _recipe_cards_<field>;
// - the plugin's the_title filter (Kitchen.labelRecipe) shows the recipe
//   "Plum cake" of 50 minutes as "Plum cake (50 min)" on its public page;
// - the card's list has the published recipes by name, from GET /recipes, and
//   the sentence below it comes from GET /recipes/<id>;
// - Gutenberg stores a dynamic block as a self-closing comment with the
//   attributes that differ from their block.json defaults (recipe 0);
// - RecipeCard.render (markup/RecipeCard.hx) draws the card from the stored
//   recipe, so a change of the recipe shows in every card without a change of
//   the post that holds the card;
// - the editor's Undo and Redo buttons take back and repeat the choice, which
//   is one undo level.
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
const blockName = "recipe-cards/card";
const latestName = "recipe-cards/latest-recipes";
const recipeType = "recipe_cards_recipe";
// The latest recipes block on a new page: inserted with the default count,
// then "Show one more" once (3 + 1).
const latestContent = '<!-- wp:recipe-cards/latest-recipes {"count":4} /-->';

/** The card of a recipe on a public page. The plugin's settings are at their defaults (test-first-vertical.py restores them). */
const card = ({ dish, slug, courses, minutes, servings, vegetarian }) =>
  '<article class="recipe-card wp-block-recipe-cards-card">' +
  `<h2 class="recipe-card__dish"><a href="${baseUrl}/?${recipeType}=${slug}">${dish}</a></h2>` +
  (courses ? `<p class="recipe-card__courses">${courses}</p>` : "") +
  `<p class="recipe-card__time">Ready in ${minutes} minutes</p><p class="recipe-card__servings">Serves ${servings} people</p>` +
  (vegetarian ? '<p class="recipe-card__tag">Vegetarian</p>' : "") +
  '<p class="recipe-card__footer">Cooked with Recipe Cards</p></article>';
const plumCake = { dish: "Plum cake", slug: "plum-cake", courses: "Dessert", minutes: 50, servings: 8, vegetarian: true };
// A recipe without stored fields, which first-vertical-wordpress.php added.
const crepes = { dish: "Crepes without a pan", slug: "crepes-without-a-pan", courses: "", minutes: 30, servings: 4, vegetarian: false };
// Every published recipe by name: those that first-vertical-wordpress.php and test-first-vertical.py added, and the plum
// cake. A name is text, never markup.
const choices = [
  "Choose a recipe",
  '<script>alert("latest")</script> & <img src=x onerror=alert(1)>',
  "Crepes without a pan",
  'Lemon <em>pancakes</em> & "syrup"',
  "Lemon pancakes",
  "Pancake basics",
  "Plum cake",
  "Secret soup",
  "Syrup, three ways",
  "Waffles for two",
];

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
  // The editor is ready when it has a post and shows its own buttons, which a guide or a modal would hide
  // (first-vertical-wordpress.php has stored the preferences that keep both closed).
  await page.waitForFunction(() => Number.isInteger(window.wp.data.select("core/editor").getCurrentPostId()), undefined, { timeout: 60_000 });
  await page.getByRole("button", { name: "Settings", exact: true }).waitFor({ state: "visible", timeout: 60_000 });
  // SCRIPT_DEBUG is on: the editor runs React's development build, not react.min.js.
  const react = await page.evaluate(() =>
    [...document.scripts].map((script) => script.src && new URL(script.src).pathname).filter((path) => /\/vendor\/react(\.min)?\.js$/.test(path)),
  );
  assert.deepEqual(react, ["/wp-includes/js/dist/vendor/react.js"], "the editor does not run React's development build");
}

/** Publish or save what the editor shows; give the post as the database has it. */
async function save(route) {
  const id = await page.evaluate(() => {
    window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
    return window.wp.data.select("core/editor").getCurrentPostId();
  });
  // savePost ends with the save. isEditedPostDirty does not tell: after Undo and Redo, WordPress 7.0 still calls the
  // saved post changed, also with one of its own blocks, such as a Spacer.
  await page.evaluate(() => window.wp.data.dispatch("core/editor").savePost());
  assert.equal(await page.evaluate(() => window.wp.data.select("core/editor").didPostSaveRequestSucceed()), true, "the post was not saved");
  const post = await page.evaluate((path) => window.wp.apiFetch({ path }), `/wp/v2/${route}/${id}?context=edit`);
  assert.equal(post.status, "publish");
  return { id, content: post.content.raw, link: post.link, title: post.title, meta: post.meta };
}

/** The public page's HTML as WordPress sent it. */
async function frontEnd(link) {
  const response = await page.goto(link, { waitUntil: "domcontentloaded" });
  assert.equal(response?.status(), 200);
  return response.text();
}

/** The cards of a public page are exactly `expected`. */
function cardsAre(html, expected) {
  assert.deepEqual(html.match(/<article class="recipe-card[ "][\s\S]*?<\/article>/g) ?? [], expected);
}

function attributes() {
  return page.evaluate(() =>
    window.wp.data
      .select("core/block-editor")
      .getBlocks()
      .map((block) => ({ name: block.name, isValid: block.isValid, attributes: block.attributes })),
  );
}

/** Insert a block the way an author does: the inserter, a search, a click. */
async function insert(title) {
  await page.getByRole("button", { name: "Block Inserter", exact: true }).click();
  await page.getByRole("searchbox", { name: "Search" }).fill(title);
  await page.getByRole("option", { name: title }).click();
}

/** Open a panel of the editor's settings sidebar when it is closed. */
async function openPanel(title) {
  const toggle = page.getByRole("button", { name: title, exact: true });
  try {
    await toggle.waitFor({ state: "visible", timeout: 30_000 });
    if ((await toggle.getAttribute("aria-expanded")) === "false") await toggle.click();
    await expect(toggle).toHaveAttribute("aria-expanded", "true");
  } catch (error) {
    // What the sidebar shows in place of the panel, and what may cover it.
    const seen = await page.evaluate(() => {
      const texts = (selector) => [...document.querySelectorAll(selector)].map((element) => element.textContent.trim().slice(0, 200));
      return {
        dialogs: texts('[role="dialog"]'),
        tabs: [...document.querySelectorAll('.interface-complementary-area [role="tab"]')].map((tab) => `${tab.textContent}: aria-selected ${tab.getAttribute("aria-selected")}`),
        panels: texts(".interface-complementary-area .components-panel__body-toggle"),
        sidebar: window.wp.data.select("core/interface").getActiveComplementaryArea("core") ?? null,
        selected: window.wp.data.select("core/block-editor").getSelectedBlock()?.name ?? null,
      };
    });
    console.error(JSON.stringify({ missing: title, ...seen }, null, 2));
    throw error;
  }
}

const canvas = page.frameLocator('iframe[name="editor-canvas"]');
// The controls of the panel "Recipe details".
const minutes = page.getByRole("spinbutton", { name: "Cooking time in minutes", exact: true });
const servings = page.getByRole("spinbutton", { name: "Servings", exact: true });
const vegetarian = page.getByRole("checkbox", { name: "Vegetarian", exact: true });
// The card's list, and the sentence that says what the card shows.
const choice = canvas.getByRole("combobox", { name: "Recipe", exact: true });
const says = canvas.locator('.recipe-card-editor [aria-live="polite"]');

/** The card, the only block, shows the recipe `id`: in its attribute, its list and its sentence. */
async function cardShows(id, sentence) {
  await expect(choice).toHaveValue(String(id));
  await expect(says).toHaveText(sentence);
  assert.deepEqual(await attributes(), [{ name: blockName, isValid: true, attributes: { recipe: id } }]);
}

function history() {
  return page.evaluate(() => ({
    undo: window.wp.data.select("core/editor").hasEditorUndo(),
    redo: window.wp.data.select("core/editor").hasEditorRedo(),
  }));
}

// A new recipe: its name, its fields in the plugin's panel, and its course.
await openEditor(`/wp-admin/post-new.php?post_type=${recipeType}`);
await canvas.getByRole("textbox", { name: "Name of the dish" }).fill(plumCake.dish);
await openPanel("Recipe details");
await expect(minutes).toHaveValue("30");
await expect(servings).toHaveValue("4");
await expect(vegetarian).not.toBeChecked();
await minutes.fill("50");
await servings.fill("8");
await vegetarian.check();
await openPanel("Courses");
await page.getByRole("checkbox", { name: plumCake.courses, exact: true }).check();
const recipe = await save(recipeType);
assert.deepEqual(recipe.title, { raw: "Plum cake", rendered: "Plum cake (50 min)" });
assert.deepEqual(recipe.meta, { _recipe_cards_minutes: 50, _recipe_cards_servings: 8, _recipe_cards_vegetarian: true });
assert.ok((await frontEnd(recipe.link)).includes("Plum cake (50 min)"), "the recipe's page does not show its name through the_title");

// A post with the card of that recipe, chosen from the list.
await openEditor("/wp-admin/post-new.php");
await canvas.getByRole("textbox", { name: "Add title" }).fill("Sunday baking");
await insert("Recipe card");
await cardShows(0, "The card shows the recipe that you choose.");
assert.deepEqual(await choice.locator("option").allTextContents(), choices);
await choice.selectOption({ label: plumCake.dish });
await cardShows(recipe.id, "Ready in 50 minutes");
const first = await save("posts");
const firstContent = `<!-- wp:recipe-cards/card {"recipe":${recipe.id}} /-->`;
assert.equal(first.content, firstContent);
cardsAre(await frontEnd(first.link), [card(plumCake)]);

// The recipe takes longer: the panel shows the stored fields, and the card follows without a change of its post.
await openEditor(`/wp-admin/post.php?post=${recipe.id}&action=edit`);
await openPanel("Recipe details");
await expect(minutes).toHaveValue("50");
await expect(servings).toHaveValue("8");
await expect(vegetarian).toBeChecked();
await minutes.fill("55");
await save(recipeType);
cardsAre(await frontEnd(first.link), [card({ ...plumCake, minutes: 55 })]);

// Another recipe for the card, then Undo and Redo.
await openEditor(`/wp-admin/post.php?post=${first.id}&action=edit`);
await cardShows(recipe.id, "Ready in 55 minutes");
assert.deepEqual(await history(), { undo: false, redo: false });
await choice.selectOption({ label: crepes.dish });
await expect(says).toHaveText("Ready in 30 minutes");
const crepesId = Number(await choice.inputValue());
assert.ok(crepesId > 0 && crepesId !== recipe.id);
await cardShows(crepesId, "Ready in 30 minutes");
await page.getByRole("button", { name: "Undo", exact: true }).click();
await cardShows(recipe.id, "Ready in 55 minutes");
assert.deepEqual(await history(), { undo: false, redo: true }, "the choice made more than one undo level");
await page.getByRole("button", { name: "Redo", exact: true }).click();
await cardShows(crepesId, "Ready in 30 minutes");
const second = await save("posts");
assert.equal(second.content, `<!-- wp:recipe-cards/card {"recipe":${crepesId}} /-->`);
await openEditor(`/wp-admin/post.php?post=${first.id}&action=edit`);
await cardShows(crepesId, "Ready in 30 minutes");
cardsAre(await frontEnd(second.link), [card(crepes)]);

// The latest recipes block, on a page.
await openEditor("/wp-admin/post-new.php?post_type=page");
await canvas.getByRole("textbox", { name: "Add title" }).fill("Latest recipes in the editor");
await insert("Latest recipes");
assert.deepEqual(await attributes(), [{ name: latestName, isValid: true, attributes: { count: 3 } }]);
await canvas.getByText("Latest recipes: 3").waitFor({ state: "visible" });
await canvas.getByRole("button", { name: "Show one more" }).click();
await canvas.getByText("Latest recipes: 4").waitFor({ state: "visible" });
const latest = await save("pages");
assert.equal(latest.content, latestContent);
const items = (await frontEnd(latest.link)).match(/<li class="latest-recipes__item">.*?<\/li>/g) ?? [];
// The site has more than four published recipes by now, so the block lists four, the plum cake first.
assert.equal(items.length, 4, "the public page does not list four recipes");
assert.equal(
  items[0],
  `<li class="latest-recipes__item"><a href="${baseUrl}/?${recipeType}=plum-cake">Plum cake</a> <span class="latest-recipes__time">55 min</span></li>`,
);

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-first-vertical-editor-v2",
    recipe: recipe.id,
    link: second.link,
    firstContent: first.content,
    secondContent: second.content,
    latestContent: latest.content,
    outcome: "passed",
  })}\n`,
);
