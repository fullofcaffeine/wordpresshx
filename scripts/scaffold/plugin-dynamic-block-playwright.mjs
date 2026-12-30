// The plugin declares two blocks in one WordPress.plugin call: the dynamic
// card and the static note. First insert both the way an author does, through
// the inserter, fill them in, publish, and read the stored content and the
// public page; the editor must load the plugin's one editor script once.
// Then insert the dynamic block with hostile attributes, publish, and read the
// public page; then change the attributes through the block's Haxe edit view,
// save, and read the page again. Expected values below are written by hand:
//
// - Gutenberg stores a dynamic block as a self-closing comment with the
//   attributes that differ from their block.json defaults, in the block
//   type's attribute order (getCommentAttributes), as JSON in which
//   serializeAttributes writes < > & and \" as the escapes \u003c \u003e
//   \u0026 \u0022;
// - the render function (CardView.render in the fixture) writes the title as
//   esc_html text and esc_attr attribute text, which write & < > " ' as
//   &amp; &lt; &gt; &quot; &#039;, the count as Int text, "Featured" only
//   when highlighted is true, and the post type, post ID and query ID of its
//   block context: on a single post's page, render_block() gives the card
//   that post's type and ID, and no Query Loop gives it a query ID;
// - in the editor, ServerPreview shows what the block renderer REST endpoint
//   renders for the attributes being edited, with the edited post as the
//   current post, and renders again when an attribute changes;
// - no script of the editor loads on a public page;
// - a public page gets just the views of its blocks and the shared runtime
//   once. The card script marks its cards and the note script counts words.
// - the_content's later filters (wptexturize and others) leave text made of
//   character references, letters, digits, and spaces unchanged;
// - a dynamic block saves its inner blocks (InnerBlocks.Content) inside its
//   comment, each serialized as the post stores it and joined by blank lines,
//   so a card stored with a paragraph keeps it when its title changes, though
//   its edit view shows no inner blocks; WordPress renders the paragraph,
//   with wp-block-paragraph (block_core_paragraph_add_class), and the render
//   function prints it after its own markup (BlockContent).
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [baseUrl, blockName, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.equal(blockName, "typed-cards/card");
const noteName = "typed-cards/note";
assert.ok(evidencePath, "evidence path is required");

const hostileTitle = "<img src=x onerror=alert(1)> \"Tom\" & 'Jerry'";
const escapedTitle = "&lt;img src=x onerror=alert(1)&gt; &quot;Tom&quot; &amp; &#039;Jerry&#039;";
const firstContent =
  '<!-- wp:typed-cards/card {"count":2,"highlighted":true,"title":"\\u003cimg src=x onerror=alert(1)\\u003e \\u0022Tom\\u0022 \\u0026 \'Jerry\'"} /-->';
// The render function's root gets the generated class, as get_block_wrapper_attributes() gives it;
// the post's own page gives the card the post's type and ID as its context.
const firstMarkup = (postId) =>
  `<section class="typed-card wp-block-typed-cards-card" data-title="${escapedTitle}" data-post-type="post"><h2>${escapedTitle}</h2>` +
  `<p>2 items</p><strong>Featured</strong><p class="typed-card__context">Post ${postId} in query 0</p></section>`;
// "Add item" makes the count 3 and the "Highlighted" toggle makes highlighted
// false; both equal their defaults, so the comment keeps only the title, and
// the server renders the defaults.
const secondTitle = "Second title";
const secondContent = '<!-- wp:typed-cards/card {"title":"Second title"} /-->';
const storedContent = (title) =>
  `<!-- wp:typed-cards/card {"title":"${title}"} -->\n<!-- wp:paragraph -->\n<p>Kept text</p>\n<!-- /wp:paragraph -->\n<!-- /wp:typed-cards/card -->`;
// Compared with the whitespace between tags removed: $content keeps the line breaks around the paragraph.
const storedMarkup = (postId) =>
  '<section class="typed-card wp-block-typed-cards-card" data-title="Stored title" data-post-type="post"><h2>Stored title</h2>' +
  `<p>3 items</p><p class="typed-card__context">Post ${postId} in query 0</p><p class="wp-block-paragraph">Kept text</p></section>`;
const secondMarkup = (postId) =>
  '<section class="typed-card wp-block-typed-cards-card" data-title="Second title" data-post-type="post"><h2>Second title</h2>' +
  `<p>3 items</p><p class="typed-card__context">Post ${postId} in query 0</p></section>`;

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
await Promise.all([
  page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }),
  page.locator("#wp-submit").click(),
]);

async function openEditor(path) {
  await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
  await page
    .locator(".edit-post-layout, .interface-interface-skeleton")
    .first()
    .waitFor({ state: "visible", timeout: 120_000 });
  await page.waitForFunction(
    (name) => window.wp?.blocks?.getBlockType(name) !== undefined,
    blockName,
    { timeout: 60_000 },
  );
}

async function saveAndRead(id) {
  await page.evaluate(() => window.wp.data.dispatch("core/editor").savePost());
  await page.waitForFunction(
    () =>
      !window.wp.data.select("core/editor").isSavingPost() &&
      !window.wp.data.select("core/editor").isEditedPostDirty(),
    undefined,
    { timeout: 60_000 },
  );
  return page.evaluate(async (postId) => {
    const post = await window.wp.apiFetch({ path: `/wp/v2/posts/${postId}?context=edit` });
    return { content: post.content.raw, link: post.link, status: post.status };
  }, id);
}

/** The public page's HTML as WordPress sent it; page.content() would return the browser's re-serialized DOM. */
async function frontEnd(link) {
  const response = await page.goto(link, { waitUntil: "domcontentloaded" });
  assert.equal(response?.status(), 200);
  return response.text();
}

/** The rendered card elements, for a failure message. */
function cards(html) {
  return html.match(/<section class="typed-card[^"]*"[\s\S]*?<\/section>/g) ?? [];
}

/**
 * The server-rendered preview of the card in the editor canvas: the section that ServerPreview
 * shows inside the card's edit view, once its heading reads `title`.
 */
async function previewShows(canvas, title, postId) {
  const preview = canvas.locator('[data-type="typed-cards/card"] section.typed-card');
  await preview.locator("h2", { hasText: title }).waitFor({ state: "visible", timeout: 60_000 });
  const shown = await preview.evaluate((section) => ({
    title: section.querySelector("h2")?.textContent,
    postType: section.getAttribute("data-post-type"),
    context: section.querySelector(".typed-card__context")?.textContent,
    classes: section.className.split(" "),
  }));
  assert.equal(shown.title, title);
  // The block renderer endpoint renders with the edited post as the current post.
  assert.equal(shown.postType, "post");
  assert.equal(shown.context, `Post ${postId} in query 0`);
  assert.ok(shown.classes.includes("wp-block-typed-cards-card"), `the preview is not the server's markup: ${shown.classes}`);
  return shown;
}

/** The class names of the first element in `html` that matches `pattern`, which captures its class attribute. */
function classesOf(html, pattern) {
  const match = html.match(pattern);
  assert.ok(match, `no element matches ${pattern}: ${html}`);
  return new Set(match[1].split(" "));
}

// Both blocks through the inserter, in one new post.
await openEditor("/wp-admin/post-new.php");
const twoBlockCanvas = page.frameLocator('iframe[name="editor-canvas"]');
await twoBlockCanvas.getByRole("textbox", { name: "Add title" }).fill("Two blocks");
// The other plugins in this site have blocks titled "Typed note", so the note has a title of its own.
// The inserter panel stays open after an insertion, and its toggle would close it.
for (const [title, field] of [
  ["Typed card", "Card title"],
  ["Card note", "Note message"],
]) {
  const search = page.getByRole("searchbox", { name: "Search" });
  if (!(await search.isVisible())) {
    await page.getByRole("button", { name: "Block Inserter", exact: true }).click();
  }
  await search.fill(title);
  await page.getByRole("option", { name: title }).click();
  await twoBlockCanvas.getByLabel(field).waitFor({ state: "visible" });
}
const twoBlockDraftId = await page.evaluate(() => window.wp.data.select("core/editor").getCurrentPostId());
// Before any edit, the preview is the server's markup for the default attributes.
const previewBefore = await previewShows(twoBlockCanvas, "Untitled", twoBlockDraftId);
await twoBlockCanvas.getByLabel("Card title").fill("Pancakes");
// The preview follows the edited title: the block renderer endpoint rendered it again.
const previewAfter = await previewShows(twoBlockCanvas, "Pancakes", twoBlockDraftId);
await twoBlockCanvas.getByLabel("Note message").fill("Serve warm");
// Block supports, set as their controls set them: an additional CSS class and an alignment
// for the card, a preset background for the note.
await page.evaluate(() => {
  const editor = window.wp.data.select("core/block-editor");
  const blocks = editor.getBlocks();
  const card = blocks.find((block) => block.name === "typed-cards/card");
  const note = blocks.find((block) => block.name === "typed-cards/note");
  window.wp.data.dispatch("core/block-editor").updateBlockAttributes(card.clientId, { className: "extra-one", align: "wide" });
  window.wp.data.dispatch("core/block-editor").updateBlockAttributes(note.clientId, { backgroundColor: "vivid-red" });
});
// The editor shows the additional class on the card's wrapper (useBlockProps).
await twoBlockCanvas.locator('[data-type="typed-cards/card"].extra-one').waitFor({ state: "visible" });
const twoBlockScripts = await page.evaluate(() =>
  [...document.querySelectorAll("script[src]")]
    .map((script) => script.getAttribute("src"))
    .filter((src) => src.includes("/plugins/typed-cards/")),
);
// Two scripts, each loaded once: the block script, registered once under its asset file's
// handle, serves both blocks; the editor extensions script runs the plugin's editor
// entries, which mark the editor page and register the sidebar.
assert.equal(twoBlockScripts.length, 2, `the editor loaded the plugin's scripts ${JSON.stringify(twoBlockScripts)}`);
assert.match(twoBlockScripts[0], /\/wp-content\/plugins\/typed-cards\/editor\/editor\.js\?ver=[0-9a-f]{20}$/);
assert.match(twoBlockScripts[1], /\/wp-content\/plugins\/typed-cards\/editor\/extensions\.js\?ver=[0-9a-f]{20}$/);
assert.deepEqual(
  await page.evaluate(() => ({
    marker: document.documentElement.getAttribute("data-typed-cards"),
    sidebar: window.wp.plugins.getPlugin("typed-cards-card-editor") !== undefined,
  })),
  { marker: "loaded", sidebar: true },
  "the editor extensions script did not run the plugin's editor entries",
);
const twoBlockId = await page.evaluate(() => {
  window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
  return window.wp.data.select("core/editor").getCurrentPostId();
});
const twoBlocks = await saveAndRead(twoBlockId);
assert.equal(twoBlocks.status, "publish");
// Gutenberg stores the dynamic card as a self-closing comment with the attributes that differ
// from their defaults, and the static note as the HTML its save view wrote, where
// useBlockProps.save() put the generated class and the background's classes.
const savedCard = twoBlocks.content.match(/^<!-- wp:typed-cards\/card (\{.*\}) \/-->\n\n/);
assert.ok(savedCard, `the card is not stored first: ${twoBlocks.content}`);
assert.deepEqual(JSON.parse(savedCard[1]), { title: "Pancakes", className: "extra-one", align: "wide" });
assert.match(
  twoBlocks.content,
  /<!-- wp:typed-cards\/note \{"backgroundColor":"vivid-red"\} -->\n<aside class="[^"]*"><p class="typed-note__message">Serve warm<\/p><\/aside>\n<!-- \/wp:typed-cards\/note -->$/,
);
const savedNote = classesOf(twoBlocks.content, /<aside class="([^"]*)">/);
assert.deepEqual(
  savedNote,
  new Set(["wp-block-typed-cards-note", "typed-note", "has-vivid-red-background-color", "has-background"]),
);
// Publish the editor's saved markup on two separate pages too. Neither view may
// run on the other page, even if it would find no matching elements there.
const [cardOnly, noteOnly, plainPage] = await page.evaluate(async ([card, note]) => {
  const publish = async (title, content) => {
    const post = await window.wp.apiFetch({
      path: "/wp/v2/posts",
      method: "POST",
      data: { title, status: "publish", content },
    });
    return post.link;
  };
  return [
    await publish("Just the card", card),
    await publish("Just the note", note),
    await publish("No card", "<!-- wp:paragraph -->\n<p>No card here</p>\n<!-- /wp:paragraph -->"),
  ];
}, [savedCard[0], twoBlocks.content.slice(savedCard[0].length)]);
const twoBlockPage = await frontEnd(twoBlocks.link);
// The server-rendered card's root: its own class first, then core's wrapper classes.
const renderedCard = twoBlockPage.match(
  new RegExp(
    `<section class="(typed-card [^"]*)" data-title="Pancakes" data-post-type="post"><h2>Pancakes</h2><p>3 items</p>` +
      `<p class="typed-card__context">Post ${twoBlockId} in query 0</p></section>`,
  ),
);
assert.ok(renderedCard, `the public page lacks the server-rendered card: ${JSON.stringify(cards(twoBlockPage))}`);
assert.deepEqual(new Set(renderedCard[1].split(" ")), new Set(["typed-card", "wp-block-typed-cards-card", "extra-one", "alignwide"]));
assert.deepEqual(classesOf(twoBlockPage, /<aside class="([^"]*)"><p class="typed-note__message">Serve warm<\/p><\/aside>/), savedNote);
// The card's stylesheet and both view scripts, each under its own handle, load on the page
// that shows the card: WordPress enqueues a block's assets when it renders the block. WordPress 7.0
// prints a small block stylesheet inline (wp_maybe_inline_styles, up to 40000 bytes in all), under
// the handle with "-inline-css" and with the stylesheet's address as its sourceURL.
const styleElement = twoBlockPage.match(/<style id="typed-cards-card-style-inline-css">([\s\S]*?)<\/style>/);
assert.ok(styleElement, "the page with a card lacks the card's stylesheet");
assert.ok(styleElement[1].includes('.typed-card[data-view="ready"] {'), `the inline stylesheet is not the card's: ${styleElement[1]}`);
const styleLink = styleElement[1].match(/\/\*# sourceURL=(\S+) \*\//);
assert.ok(styleLink, `the inline stylesheet names no source: ${styleElement[1]}`);
assert.match(styleLink[1], /\/wp-content\/plugins\/typed-cards\/blocks\/card\/style\.css(?:\?ver=[^ ]*)?$/);
function checkViews(html, names) {
  const scripts = [...html.matchAll(/<script[^>]* src=['"]([^'"]+\/wp-content\/plugins\/typed-cards\/[^'"]+)['"][^>]*>/g)];
  assert.deepEqual(
    scripts.map(([, src]) => new URL(src).pathname),
    names.map((name) => "/wp-content/plugins/typed-cards/view/" + name + ".js"),
  );
  for (const [index, [tag, src]] of scripts.entries()) {
    assert.ok(tag.includes("wphx-typed-cards-view--" + names[index] + "-js"), tag);
    assert.match(tag, /\bdefer\b/);
    assert.match(src, /\.js\?ver=[0-9a-f]{20}$/);
  }
  return scripts.map(([, src]) => src);
}
// Count the actual, uncompressed on-page view scripts, including the runtime.
// Deferred scripts have finished before DOMContentLoaded, even on a cache hit.
const viewBytes = () =>
  page.evaluate(() =>
    performance
      .getEntriesByType("resource")
      .filter((resource) => resource.initiatorType === "script" && resource.name.includes("/plugins/typed-cards/view/"))
      .reduce((total, resource) => total + resource.decodedBodySize, 0),
  );
const viewScripts = checkViews(twoBlockPage, ["shared", "block-card", "block-note"]);
const bothBytes = await viewBytes();
// The view script ran in the browser: it marked the one card and counted it, and the stylesheet's
// rule for a marked card applies.
const viewed = await page.evaluate(() => ({
  counted: document.documentElement.getAttribute("data-typed-cards-view"),
  words: document.documentElement.getAttribute("data-typed-notes-view"),
  cards: [...document.querySelectorAll("section.typed-card")].map((card) => card.getAttribute("data-view")),
  border: [...document.querySelectorAll("section.typed-card")].map((card) => getComputedStyle(card).borderTopStyle),
}));
assert.deepEqual(viewed, { counted: "1", words: "2", cards: ["ready"], border: ["dashed"] });
function germanPage(link) {
  const url = new URL(link);
  url.searchParams.set("wphx_view_de", "1");
  return url.toString();
}
const viewMarkers = () =>
  page.evaluate(() => [
    document.documentElement.getAttribute("data-typed-cards-view"),
    document.documentElement.getAttribute("data-typed-notes-view"),
    document.documentElement.getAttribute("data-view-label"),
  ]);
checkViews(await frontEnd(germanPage(cardOnly)), ["shared", "block-card"]);
assert.deepEqual(await viewMarkers(), ["1", null, "Lesenotizen"]);
const cardBytes = await viewBytes();
const noteHtml = await frontEnd(germanPage(noteOnly));
checkViews(noteHtml, ["shared", "block-note"]);
assert.deepEqual(await viewMarkers(), [null, "2", "Lesenotizen"]);
const noteBytes = await viewBytes();
assert.ok(cardBytes > 0 && cardBytes < bothBytes && noteBytes > 0 && noteBytes < bothBytes, JSON.stringify({ bothBytes, cardBytes, noteBytes }));
const plainHtml = await frontEnd(plainPage);
assert.ok(plainHtml.includes("No card here"));
checkViews(plainHtml, []);
assert.deepEqual(await viewMarkers(), [null, null, null]);
for (const html of [plainHtml, noteHtml]) {
  assert.ok(!html.includes("typed-cards-card-style") && !html.includes("blocks/card/style.css"), "a page without a card loaded its style");
}

await openEditor("/wp-admin/post-new.php");
const registered = await page.evaluate((name) => {
  const type = window.wp.blocks.getBlockType(name);
  const script = document.getElementById("wphx-typed-cards-editor-js");
  return {
    title: type.title,
    category: type.category,
    attributes: Object.fromEntries(
      ["count", "highlighted", "title"].map((key) => [key, type.attributes[key]]),
    ),
    editorScriptSrc: script ? script.getAttribute("src") : null,
  };
}, blockName);
// Title, category, and attributes come from block.json through WordPress's server registration.
assert.deepEqual(registered.attributes, {
  count: { type: "integer", default: 3 },
  highlighted: { type: "boolean", default: false },
  title: { type: "string", default: "Untitled" },
});
assert.equal(registered.title, "Typed card");
assert.equal(registered.category, "widgets");
assert.match(
  registered.editorScriptSrc ?? "",
  /\/wp-content\/plugins\/typed-cards\/editor\/editor\.js\?ver=[0-9a-f]{20}$/,
);

const postId = await page.evaluate(
  async ({ name, title }) => {
    const block = window.wp.blocks.createBlock(name, { title, count: 2, highlighted: true });
    window.wp.data.dispatch("core/block-editor").resetBlocks([block]);
    window.wp.data.dispatch("core/editor").editPost({ title: "Typed card post", status: "publish" });
    return window.wp.data.select("core/editor").getCurrentPostId();
  },
  { name: blockName, title: hostileTitle },
);
const first = await saveAndRead(postId);
assert.equal(first.status, "publish");
assert.equal(first.content, firstContent);
const firstPage = await frontEnd(first.link);
assert.ok(firstPage.includes(firstMarkup(postId)), `the public page lacks the server-rendered, escaped card: ${JSON.stringify(cards(firstPage))}`);
assert.ok(!firstPage.includes("<img src=x"), "a raw attribute value reached the public page");

// Reopen the post and change every attribute through the edit view in the editor canvas.
await openEditor(`/wp-admin/post.php?post=${postId}&action=edit`);
const reloaded = await page.evaluate(() =>
  window.wp.data
    .select("core/block-editor")
    .getBlocks()
    .map((block) => ({ name: block.name, isValid: block.isValid, attributes: block.attributes })),
);
assert.equal(reloaded.length, 1);
assert.equal(reloaded[0].name, blockName);
assert.equal(reloaded[0].isValid, true);
assert.equal(reloaded[0].attributes.title, hostileTitle);
const canvas = page.frameLocator('iframe[name="editor-canvas"]');
// The preview of the stored attributes, with the hostile title escaped by the server.
await previewShows(canvas, hostileTitle, postId);
assert.equal(await canvas.locator('[data-type="typed-cards/card"] section.typed-card img').count(), 0, "a raw attribute value reached the preview");
await canvas.getByLabel("Card title").fill(secondTitle);
await previewShows(canvas, secondTitle, postId);
await canvas.getByRole("button", { name: "Add item" }).click();
// CountStars.tsx, a React component in TypeScript inside the Haxe view. A star under the pointer
// shows in the component's own useState, without changing the block; a click sets the attribute.
const stars = canvas.getByRole("group", { name: "Item count" });
const shownStars = async (text) =>
  assert.equal((await stars.getByRole("button").allTextContents()).join(""), text);
await shownStars("★★★☆☆");
await stars.getByRole("button", { name: "5 items" }).hover();
await stars.getByText("★").nth(4).waitFor({ state: "visible" });
const countAttribute = () =>
  page.evaluate(() => window.wp.data.select("core/block-editor").getBlocks()[0].attributes.count);
assert.equal(await countAttribute(), 3);
await stars.getByRole("button", { name: "5 items" }).click();
assert.equal(await countAttribute(), 5);
assert.equal(await stars.getByRole("button", { name: "5 items" }).getAttribute("aria-pressed"), "true");
// Back to the default count, which the stored comment leaves out; the server's markup follows it.
await stars.getByRole("button", { name: "3 items" }).click();
assert.equal(await countAttribute(), 3);
// TitleMeter, a React component of an npm package in the bundle, keeps state with a hook: it uses the page's one React.
await canvas.getByRole("button", { name: "Title length" }).click();
await canvas.getByRole("button", { name: `${secondTitle.length} characters` }).waitFor({ state: "visible" });
// The ToggleControl, with a label translated through @wordpress/i18n (wp-i18n, which only the
// editor-plugin and data-store catalogs map).
await canvas.getByLabel("Highlighted").click();
// The highlighted card gave the component its "loud" tone; now it has the "calm" one.
await canvas.locator(".count-stars.is-calm").waitFor({ state: "visible" });
const edited = await page.evaluate(() => {
  const [block] = window.wp.data.select("core/block-editor").getBlocks();
  return { title: block.attributes.title, count: block.attributes.count, highlighted: block.attributes.highlighted };
});
assert.deepEqual(edited, { title: secondTitle, count: 3, highlighted: false });
const second = await saveAndRead(postId);
assert.equal(second.content, secondContent);
const secondPage = await frontEnd(second.link);
assert.ok(secondPage.includes(secondMarkup(postId)), `the public page did not change with the edited attributes: ${JSON.stringify(cards(secondPage))}`);
assert.ok(!secondPage.includes(escapedTitle), "the public page still shows the first title");

// A card stored with a paragraph inside it, as a template, a pattern or another tool may store one, through the REST
// API of the editor's page (the public page has no wp.apiFetch).
await openEditor("/wp-admin/post-new.php");
const storedId = await page.evaluate(
  async (content) => (await window.wp.apiFetch({ path: "/wp/v2/posts", method: "POST", data: { title: "Stored card", content, status: "publish" } })).id,
  storedContent("Stored"),
);
await openEditor(`/wp-admin/post.php?post=${storedId}&action=edit`);
const storedTree = await page.evaluate(() =>
  window.wp.data.select("core/block-editor").getBlocks().map((block) => ({
    name: block.name,
    valid: block.isValid,
    inner: block.innerBlocks.map((inner) => ({ name: inner.name, valid: inner.isValid, content: String(inner.attributes.content) })),
  })),
);
assert.deepEqual(storedTree, [{ name: blockName, valid: true, inner: [{ name: "core/paragraph", valid: true, content: "Kept text" }] }]);
await page.frameLocator('iframe[name="editor-canvas"]').getByLabel("Card title").fill("Stored title");
const kept = await saveAndRead(storedId);
assert.equal(kept.content, storedContent("Stored title"), "the card did not keep its stored paragraph");
const keptPage = (await frontEnd(kept.link)).replace(/>\s+</g, "><");
assert.ok(keptPage.includes(storedMarkup(storedId)), `the public page lacks the stored paragraph: ${JSON.stringify(cards(keptPage))}`);

// Appearance > Widgets, the block widgets editor, which the lane's must-use plugin opens
// by registering a widget area. WordPress loads every block's editor script there, so the
// card is registered; the editor extensions script, whose sidebar needs wp-editor, is not
// loaded. The lane checks afterwards that no request called _doing_it_wrong().
await page.goto(`${baseUrl}/wp-admin/widgets.php`, { waitUntil: "domcontentloaded" });
await page.waitForFunction(
  (name) => window.wp?.blocks?.getBlockType(name) !== undefined && document.querySelector(".edit-widgets-header, .edit-widgets-block-editor") !== null,
  blockName,
  { timeout: 120_000 },
);
const widgetsScripts = await page.evaluate(() =>
  [...document.querySelectorAll("script[src]")]
    .map((script) => new URL(script.src).pathname)
    .filter((path) => path.startsWith("/wp-content/plugins/typed-cards/")),
);
assert.deepEqual(widgetsScripts, ["/wp-content/plugins/typed-cards/editor/editor.js"], "the widgets editor loaded other scripts of the plugin");
assert.equal(
  await page.evaluate(() => window.wp.plugins === undefined || window.wp.plugins.getPlugin("typed-cards-card-editor") === undefined),
  true,
  "the plugin's sidebar was registered in the widgets editor",
);

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleErrors, [], "editor logged console errors");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-plugin-dynamic-block-editor-v3",
    block: blockName,
    twoBlocks: { blocks: [blockName, noteName], content: twoBlocks.content, editorScripts: twoBlockScripts },
    registered,
    firstContent: first.content,
    secondContent: second.content,
    keptInnerBlocks: kept.content,
    frontEndFollowsAttributes: true,
    preview: { before: previewBefore.title, after: previewAfter.title },
    frontEndAssets: { style: styleLink[1], viewScripts, viewed, bothBytes, cardBytes, noteBytes },
    widgetsEditorScripts: widgetsScripts,
    outcome: "passed",
  })}\n`,
);
