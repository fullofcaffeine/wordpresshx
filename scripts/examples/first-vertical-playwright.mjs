// Write a recipe with Recipe Cards (examples/first-vertical) in the real
// WordPress editor, put its card into a post, and read the public pages; then
// change the recipe, and choose another one for the card. Expected values are
// written by hand:
//
// - this WordPress has every name that the SDK imports from its packages;
// - the title field asks for the "Name of the dish" (Kitchen.askForDish), the
//   panel "Recipe details" has a control for each field of Recipe.hx, with its
//   default (30, 4, off), and WordPress stores each value under the key
//   _recipe_cards_<field>;
// - the plugin's the_title filter (Kitchen.labelRecipe) shows the recipe
//   "Plum cake" of 50 minutes as "Plum cake (50 min)" on its public page;
// - the card's list has the published recipes by name, from GET /recipes, and
//   the sentence below it comes from GET /recipes/<id>;
// - "Save in the recipe" sends the cooking time in the card to
//   PATCH /recipes/<id>, which changes the recipe and not the post with the
//   card; the server keeps at least 1 minute, and the card shows its answer;
// - the ingredient block stores the paragraph of IngredientViews.save, with
//   Units.line's text: 250 g are 8.82 ounces, 9 as a whole number. The comment
//   has the attributes in the order of block.json, whose keys wphx sorts;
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
// neither in this run, so nothing is allowed. The current release (the
// argument "current-wordpress") logs one warning about a style of its own,
// and only that one is allowed there.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { expect as playwrightExpect } from "@playwright/test";
import { chromium } from "playwright";

const [baseUrl, sdkNames, ...rest] = process.argv.slice(2);
const evidencePath = rest.pop();
const currentWordPress = rest.includes("current-wordpress");
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.ok(evidencePath, "evidence path is required");
const blockName = "recipe-cards/card";
const latestName = "recipe-cards/latest-recipes";
const ingredientName = "recipe-cards/ingredient";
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
// WordPress 7.2 enqueues this style in the editor itself (wp_enqueue_global_styles_css_custom_properties in its
// script-loader.php), and its own block-editor.js then warns about it.
const isOwnStyleWarning = (entry) =>
  entry.type() === "warning" &&
  entry.text().startsWith("global-styles-css-custom-properties-inline-css was added to the iframe incorrectly.") &&
  new URL(entry.location().url).pathname === "/wp-includes/js/dist/block-editor.js";
const pageErrors = [];
page.on("console", (entry) => {
  if ((entry.type() === "error" || entry.type() === "warning") && !(currentWordPress && isOwnStyleWarning(entry))) {
    consoleMessages.push({ type: entry.type(), text: entry.text(), url: entry.location().url });
  }
});
page.on("pageerror", (error) => pageErrors.push(error.message));

async function login(on, user, password) {
  await on.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
  // WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
  await on.locator("#user_login:focus").waitFor();
  await on.locator("#user_login").fill(user);
  await on.locator("#user_pass").fill(password);
  await Promise.all([on.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), on.locator("#wp-submit").click()]);
}
await login(page, "wordpresshx_admin", "wordpresshx-test-only");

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
// The correction of the chosen recipe, and the controls of an ingredient.
const time = canvas.getByRole("spinbutton", { name: "Cooking time in minutes", exact: true });
const correct = canvas.getByRole("button", { name: "Save in the recipe", exact: true });
const ingredient = canvas.getByRole("textbox", { name: "Ingredient", exact: true });
const grams = canvas.getByRole("spinbutton", { name: "Weight in grams", exact: true });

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

// Everything that the SDK's Haxe imports from a package of WordPress is in this WordPress, also what Recipe Cards does
// not use: a component that only a newer Gutenberg has would be undefined here. `block-editor` is `wp.blockEditor`.
const missing = await page.evaluate(
  (names) => names.filter(([part, name]) => window.wp[part.replace(/-([a-z])/g, (_, letter) => letter.toUpperCase())]?.[name] === undefined),
  [...JSON.parse(sdkNames), ["components", "NoSuchControl"]],
);
assert.deepEqual(missing, [["components", "NoSuchControl"]], "WordPress does not have a name that the SDK imports");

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

// The recipe takes longer: corrected in the card, it is the recipe that changes. The post with the card has nothing to save.
await openEditor(`/wp-admin/post.php?post=${first.id}&action=edit`);
await cardShows(recipe.id, "Ready in 50 minutes");
await expect(time).toHaveValue("50");
await time.fill("0");
await correct.click();
await cardShows(recipe.id, "Ready in 1 minute");
await expect(time).toHaveValue("1");
await time.fill("55");
await correct.click();
await cardShows(recipe.id, "Ready in 55 minutes");
await expect(correct).toBeEnabled();
assert.deepEqual(await history(), { undo: false, redo: false }, "a correction of the recipe changed the post");
cardsAre(await frontEnd(first.link), [card({ ...plumCake, minutes: 55 })]);

// The recipe's own panel shows the correction beside the other fields.
await openEditor(`/wp-admin/post.php?post=${recipe.id}&action=edit`);
await openPanel("Recipe details");
await expect(minutes).toHaveValue("55");
await expect(servings).toHaveValue("8");
await expect(vegetarian).toBeChecked();

// An ingredient on the recipe's page: with a weight, then without one, and opened again without a warning.
await insert("Ingredient");
await ingredient.fill("flour");
await expect(canvas.locator(".recipe-ingredient-editor > p")).toHaveText("flour");
await grams.fill("250");
await expect(canvas.locator(".recipe-ingredient-editor > p")).toHaveText("250 g flour (9 oz)");
const ingredientBlock = (attributes, text) =>
  `<!-- wp:recipe-cards/ingredient ${attributes} -->\n<p class="wp-block-recipe-cards-ingredient">${text}</p>\n<!-- /wp:recipe-cards/ingredient -->`;
assert.equal((await save(recipeType)).content, ingredientBlock('{"grams":250,"name":"flour"}', "250 g flour (9 oz)"));
await openEditor(`/wp-admin/post.php?post=${recipe.id}&action=edit`);
assert.deepEqual(await attributes(), [{ name: ingredientName, isValid: true, attributes: { name: "flour", grams: 250 } }]);
await ingredient.fill("<b>salt</b> & pepper");
await grams.fill("0");
const escapedSalt = ingredientBlock('{"name":"\\u003cb\\u003esalt\\u003c/b\\u003e \\u0026 pepper"}', "&lt;b>salt&lt;/b> &amp; pepper");
assert.equal((await save(recipeType)).content, escapedSalt);
await openEditor(`/wp-admin/post.php?post=${recipe.id}&action=edit`);
assert.deepEqual(await attributes(), [{ name: ingredientName, isValid: true, attributes: { name: "<b>salt</b> & pepper", grams: 0 } }]);
await frontEnd(recipe.link);
await expect(page.locator(".wp-block-recipe-cards-ingredient")).toHaveText("<b>salt</b> & pepper");

// Another recipe for the card, then Undo and Redo. The field for the correction follows the choice.
await openEditor(`/wp-admin/post.php?post=${first.id}&action=edit`);
await cardShows(recipe.id, "Ready in 55 minutes");
await time.fill("54");
await correct.click();
await cardShows(recipe.id, "Ready in 54 minutes");
assert.deepEqual(await history(), { undo: false, redo: false });
await choice.selectOption({ label: crepes.dish });
await expect(says).toHaveText("Ready in 30 minutes");
await expect(time).toHaveValue("30");
const crepesId = Number(await choice.inputValue());
assert.ok(crepesId > 0 && crepesId !== recipe.id);
await cardShows(crepesId, "Ready in 30 minutes");
// Meanwhile somebody else corrects the plum cake: the card shows that, and not its own older correction.
await page.evaluate((id) => window.wp.apiFetch({ path: `/recipe-cards/v1/recipes/${id}`, method: "PATCH", data: { minutes: 55 } }), recipe.id);
await page.getByRole("button", { name: "Undo", exact: true }).click();
await cardShows(recipe.id, "Ready in 55 minutes");
await expect(time).toHaveValue("55");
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

// An author writes posts, but may not edit the administrator's recipe: the card says so, and the recipe stays. This page
// has no console check, because the browser itself logs the route's 404.
const authorPage = await browser.newPage({ viewport: { width: 1280, height: 900 } });
await login(authorPage, "wordpresshx_author", "wordpresshx-author-test-only");
await authorPage.goto(`${baseUrl}/wp-admin/post-new.php`, { waitUntil: "domcontentloaded" });
await authorPage.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, blockName, { timeout: 120_000 });
await authorPage.getByRole("button", { name: "Settings", exact: true }).waitFor({ state: "visible", timeout: 60_000 });
await authorPage.evaluate(
  ([name, id]) => window.wp.data.dispatch("core/block-editor").insertBlocks(window.wp.blocks.createBlock(name, { recipe: id })),
  [blockName, recipe.id],
);
const authorCard = authorPage.frameLocator('iframe[name="editor-canvas"]').locator(".recipe-card-editor");
await authorCard.getByRole("spinbutton", { name: "Cooking time in minutes", exact: true }).fill("5");
await authorCard.getByRole("button", { name: "Save in the recipe", exact: true }).click();
await expect(authorCard.locator(".components-notice")).toContainText("The recipe was not changed. You need the right to edit it.");
await expect(authorCard.locator('[aria-live="polite"]')).toHaveText("Ready in 55 minutes");
cardsAre(await frontEnd(first.link), [card(crepes)]);
assert.ok((await frontEnd(recipe.link)).includes("Plum cake (55 min)"), "an author corrected the administrator's recipe");

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-first-vertical-editor-v3",
    recipe: recipe.id,
    link: second.link,
    firstContent: first.content,
    secondContent: second.content,
    latestContent: latest.content,
    outcome: "passed",
  })}\n`,
);
