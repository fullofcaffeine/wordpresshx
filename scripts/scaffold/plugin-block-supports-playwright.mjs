// Typed block supports in WordPress 7.0's editor: the typed-supports plugin
// (packages/cli/test/plugin-block-supports), whose three static blocks
// declare `supports.layout` and `supports.spacing` in Haxe. The site runs
// Twenty Twenty-Five, whose theme.json turns on the spacing controls.
//
// One post holds a flex row, a grid gallery and a spaced box, each picked in
// the inserter. For each support, the block inspector shows its control as the
// block's supports shape it, and the support's classes and styles reach the
// block's elements in the editor, in the stored post and on the public page:
//
// - the row (layout: flex, no wrap, centred, no orientation control): the
//   inspector's Layout panel has the justification control and the wrap
//   toggle, off, and no orientation control; in the editor and on the page the
//   row itself, which holds its blocks, has is-layout-flex, the block's
//   wp-block-<name>-is-layout-flex and a wp-container-<name>-is-layout-<id>
//   class whose rule sets flex-wrap: nowrap and justify-content: center
//   (wp_get_layout_style in wp-includes/block-supports/layout.php, printed
//   prettified, as SCRIPT_DEBUG makes wp_enqueue_stored_styles print it); the
//   stored post holds no layout attribute, as the block keeps its defaults;
// - the gallery (layout: grid, minimum column width 16rem): the inspector
//   shows the minimum column width 16rem; the layout classes go to the
//   element inside it that holds its blocks, the last element with a class
//   before them (wp_render_layout_support_flag), not to the gallery's own
//   element, and the rule sets the grid's columns from 16rem;
// - the box (padding: top and bottom; margin: vertical): the inspector's
//   Dimensions panel offers padding and margin, and their controls have no
//   left, right or horizontal input; spacing set as the controls set it is
//   stored in the block's comment and written as inline styles by
//   useBlockProps.save, margin before padding and each side in the order top,
//   right, bottom, left (packages/style-engine at the pinned Gutenberg), with
//   presets as their custom properties;
// - two badges (styles: plain, the default, and framed): the Styles panel
//   lists Plain and Framed, Plain chosen while the block has no is-style-
//   class; choosing Framed adds is-style-framed to the block in the editor,
//   in its stored className and saved class, and on the public page, and the
//   badge left at the default stores no class;
// - two panels (variations: note, the default; warning, for the inserter and
//   transforms; quiet, for transforms):
//   the inserter lists Note panel and Warning panel, not the block itself;
//   inserting each gives its tone, its columns and its inner blocks; the
//   toolbar's switcher is labelled with the active variation and offers the
//   other transform variations; choosing Quiet panel there sets its tone and
//   keeps the panel's blocks; the stored post, the reloaded editor and the
//   public page hold the panels;
// - block transforms (registerBlockType's transforms, switchToBlockType in
//   @wordpress/blocks 15.13.0), each offered under its target's title and no
//   block offered as a transform into itself: the switcher of a label, and of
//   two labels selected together, offers Label list (the list's merging
//   `from` transform, which also takes one label); choosing it for one label
//   gives a list of that label, and undo the label back; choosing it for both
//   merges them into one list of their labels, in order; undo gives the two
//   labels back and redo the list; the list's switcher offers Label (the
//   label's `from` transform), which gives a label of the first label, and
//   undo gives the list back; the warning panel's switcher offers Frame (the
//   panel's `to` transform), which gives a frame of the panel's tone that
//   keeps its heading and paragraph; the stored post, the reloaded editor and
//   the public page hold the frame and the list.
//
// Expected markup is written by hand from Gutenberg's serializer: a block is
// `<!-- wp:name attributes -->\n` + its HTML + `\n<!-- /wp:name -->`; inner
// blocks are joined by "\n\n"; useBlockProps.save puts the generated class
// first. On the public page WordPress prints a static block's saved HTML,
// adds the layout classes after the element's own, and adds
// wp-block-paragraph to a paragraph.
//
// test-plugin-block-supports.py turns on SCRIPT_DEBUG for this run, so
// React's development build reports its warnings; the console must stay free
// of errors and warnings.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [baseUrl, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.ok(evidencePath, "evidence path is required");

const row = "typed-supports/row";
const gallery = "typed-supports/gallery";
const box = "typed-supports/box";
const badge = "typed-supports/badge";
const panel = "typed-supports/panel";
const labelBlock = "typed-supports/label";
const labelListBlock = "typed-supports/label-list";
const frameBlock = "typed-supports/frame";

const paragraphBlock = (text) => `<!-- wp:paragraph -->\n<p>${text}</p>\n<!-- /wp:paragraph -->`;
const rowContent =
  `<!-- wp:typed-supports/row -->\n<div class="wp-block-typed-supports-row row">${paragraphBlock("One")}\n\n${paragraphBlock("Two")}</div>\n` +
  "<!-- /wp:typed-supports/row -->";
const galleryContent =
  '<!-- wp:typed-supports/gallery -->\n<section class="wp-block-typed-supports-gallery gallery"><h2>Gallery</h2><div class="gallery__items">' +
  `${paragraphBlock("A")}\n\n${paragraphBlock("B")}\n\n${paragraphBlock("C")}</div></section>\n<!-- /wp:typed-supports/gallery -->`;
const boxStyle = { spacing: { padding: { top: "var:preset|spacing|40", bottom: "var:preset|spacing|40" }, margin: { top: "var:preset|spacing|20", bottom: "var:preset|spacing|20" } } };
const boxHtml =
  '<p class="wp-block-typed-supports-box box" style="margin-top:var(--wp--preset--spacing--20);margin-bottom:var(--wp--preset--spacing--20);' +
  'padding-top:var(--wp--preset--spacing--40);padding-bottom:var(--wp--preset--spacing--40)">Box</p>';
const boxContent =
  '<!-- wp:typed-supports/box {"style":{"spacing":{"padding":{"top":"var:preset|spacing|40","bottom":"var:preset|spacing|40"},' +
  `"margin":{"top":"var:preset|spacing|20","bottom":"var:preset|spacing|20"}}}} -->\n${boxHtml}\n<!-- /wp:typed-supports/box -->`;

const paragraphNode = (content) => ({ name: "core/paragraph", attributes: { content }, inner: [] });
const rowNode = (...texts) => ({ name: row, attributes: { label: "Row" }, inner: texts.map(paragraphNode) });
const galleryNode = (...texts) => ({ name: gallery, attributes: { heading: "Gallery" }, inner: texts.map(paragraphNode) });
const boxNode = (style) => ({ name: box, attributes: style === undefined ? { text: "Box" } : { text: "Box", style }, inner: [] });
// The badge's styles: the plain one is the default, and the framed one adds is-style-framed to the block's className
// attribute, which useBlockProps.save writes after the element's own class.
const badgeNode = (className) => ({ name: badge, attributes: className === undefined ? { text: "Badge" } : { text: "Badge", className }, inner: [] });
const plainBadge = '<!-- wp:typed-supports/badge -->\n<span class="wp-block-typed-supports-badge badge">Badge</span>\n<!-- /wp:typed-supports/badge -->';
const framedBadgeHtml = '<span class="wp-block-typed-supports-badge badge is-style-framed">Badge</span>';
const framedBadge = `<!-- wp:typed-supports/badge {"className":"is-style-framed"} -->\n${framedBadgeHtml}\n<!-- /wp:typed-supports/badge -->`;
// The panels: the comment holds the attributes that differ from their defaults, in the order of the block's attributes
// (columns, tone); WordPress's heading saves an empty h2 with its class.
const headingNode = () => ({ name: "core/heading", attributes: {}, inner: [] });
const panelNode = (columns, tone, inner) => ({ name: panel, attributes: { columns, tone }, inner });
const panelTitles = ["Note panel", "Warning panel", "Quiet panel"];
const quietPanel =
  `<!-- wp:typed-supports/panel {"tone":"quiet"} -->\n<div class="wp-block-typed-supports-panel panel">${paragraphBlock("Note")}</div>\n` +
  "<!-- /wp:typed-supports/panel -->";
// The transformed blocks: the warning panel became a frame of its tone with its blocks, and two labels a list of both.
const labelNode = (text) => ({ name: labelBlock, attributes: { label: text }, inner: [] });
const labelListNode = (labels) => ({ name: labelListBlock, attributes: { labels }, inner: [] });
const frameNode = (kind, inner) => ({ name: frameBlock, attributes: { kind }, inner });
// The titles of the switcher's items that the transforms concern: a block of the plugin that a transform may make, and the
// panel itself, which a transform must not offer to make from a panel.
const transformTitles = ["Label", "Label list", "Frame", "Varied panel"];
const warningFrame =
  '<!-- wp:typed-supports/frame {"kind":"warning"} -->\n<div class="wp-block-typed-supports-frame frame">' +
  `<!-- wp:heading -->\n<h2 class="wp-block-heading"></h2>\n<!-- /wp:heading -->\n\n${paragraphBlock("Careful")}</div>\n` +
  "<!-- /wp:typed-supports/frame -->";
const redBlueList =
  '<!-- wp:typed-supports/label-list {"labels":["red","blue"]} -->\n<p class="wp-block-typed-supports-label-list label-list">red, blue</p>\n' +
  "<!-- /wp:typed-supports/label-list -->";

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
// WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
await page.locator("#user_login:focus").waitFor();
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit", timeout: 120_000 }), page.locator("#wp-submit").click()]);
const canvas = page.frameLocator('iframe[name="editor-canvas"]');

async function openEditor(path) {
  await page.goto(`${baseUrl}${path}`, { waitUntil: "domcontentloaded" });
  await page.locator(".edit-post-layout, .interface-interface-skeleton").first().waitFor({ state: "visible", timeout: 120_000 });
  await page.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, row, { timeout: 60_000 });
  // The first visit opens the editor's welcome guide, which would cover the canvas.
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false));
  await page.evaluate(() => window.wp.data.dispatch("core/preferences").set("core", "enableChoosePatternModal", false));
  // The editor's autosave saves a new post as a draft on a timer, and a save asked for while it runs does nothing
  // (AutosaveMonitor); the test saves when it means to, so the timers are a day.
  await page.evaluate(() =>
    window.wp.data.dispatch("core/editor").updateEditorSettings({ autosaveInterval: 86_400, localAutosaveInterval: 86_400 }),
  );
  const autosave = await page.evaluate(() => {
    const settings = window.wp.data.select("core/editor").getEditorSettings();
    return { autosaveInterval: settings.autosaveInterval, localAutosaveInterval: settings.localAutosaveInterval };
  });
  assert.deepEqual(autosave, { autosaveInterval: 86_400, localAutosaveInterval: 86_400 }, "the editor keeps its autosave timers");
  // SCRIPT_DEBUG is on: the editor runs React's development build, not react.min.js.
  const react = await page.evaluate(() =>
    [...document.scripts].map((script) => script.src && new URL(script.src).pathname).filter((path) => /\/vendor\/react(\.min)?\.js$/.test(path)),
  );
  assert.deepEqual(react, ["/wp-includes/js/dist/vendor/react.js"], "the editor does not run React's development build");
}

// The block tree as the editor holds it: each block's name and validity, its attributes (a paragraph's content as
// text, none for WordPress's other blocks), and its inner blocks.
function tree() {
  return page.evaluate(() => {
    const attributesOf = (block) =>
      block.name === "core/paragraph"
        ? { content: String(block.attributes.content) }
        : block.name.startsWith("core/")
          ? {}
          : JSON.parse(JSON.stringify(block.attributes));
    const shape = (block) => ({
      name: block.name,
      valid: block.isValid,
      attributes: attributesOf(block),
      inner: block.innerBlocks.map(shape),
    });
    return window.wp.data.select("core/block-editor").getBlocks().map(shape);
  });
}

/** Wait until the editor holds `expected`, every block valid; then compare, so that a timeout fails with the tree it holds. */
async function holds(expected) {
  const valid = (nodes) => nodes.map((node) => ({ ...node, valid: true, inner: valid(node.inner) }));
  const wanted = valid(expected);
  await page
    .waitForFunction(
      (want) => {
        const shape = (block) => ({
          name: block.name,
          valid: block.isValid,
          attributes:
            block.name === "core/paragraph"
              ? { content: String(block.attributes.content) }
              : block.name.startsWith("core/")
                ? {}
                : JSON.parse(JSON.stringify(block.attributes)),
          inner: block.innerBlocks.map(shape),
        });
        return JSON.stringify(window.wp.data.select("core/block-editor").getBlocks().map(shape)) === JSON.stringify(want);
      },
      wanted,
      { timeout: 15_000 },
    )
    .catch(() => undefined);
  assert.deepEqual(await tree(), wanted);
}

/** The client IDs of the tree, as nested arrays: [id, [inner...]]. */
function ids() {
  return page.evaluate(() => {
    const shape = (block) => [block.clientId, block.innerBlocks.map(shape)];
    return window.wp.data.select("core/block-editor").getBlocks().map(shape);
  });
}

async function select(clientId) {
  await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").selectBlock(id), clientId);
}

const search = page.getByRole("searchbox", { name: "Search" });

/** Open the inserter afresh, so that it inserts where the selection is now. */
async function openInserter() {
  const toggle = page.getByRole("button", { name: "Block Inserter", exact: true });
  if (await search.isVisible()) {
    await toggle.click();
    await search.waitFor({ state: "hidden" });
  }
  await toggle.click();
  await search.waitFor({ state: "visible" });
}

/** The text `text`, whole, as a regular expression. */
const whole = (text) => new RegExp(`^${text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}$`);

/**
	Pick the block `title` in the open inserter: the first block of that title, as a search lists blocks before
	patterns. The block is found by its title, not its accessible name: an item whose icon is a Dashicon, such as a
	variation's `icon: "info"`, has the icon's glyph first in its name, as WordPress draws Dashicons with CSS generated
	content, which Chromium counts in the name.
**/
async function pick(title) {
  await search.fill("");
  await search.fill(title);
  const option = page
    .getByRole("option")
    .filter({ has: page.locator(".block-editor-block-types-list__item-title", { hasText: whole(title) }) })
    .first();
  await option.waitFor({ state: "visible", timeout: 15_000 });
  await option.click();
}

async function save(id) {
  // Typed text becomes a persistent change one second after the last key (useMarkPersistent in RichText), which edits
  // the post again; a save that starts before then leaves the post dirty, and a save asked for during another save does
  // nothing. Save once the last change is persistent and no save runs, checked in the same task as the save starts, so
  // that nothing comes between them.
  await page.evaluate(
    () =>
      new Promise((resolve, reject) => {
        const deadline = Date.now() + 15_000;
        const attempt = () => {
          const editor = window.wp.data.select("core/editor");
          if (window.wp.data.select("core/block-editor").isLastBlockChangePersistent() && !editor.isAutosavingPost() && !editor.isSavingPost()) {
            resolve(window.wp.data.dispatch("core/editor").savePost());
          } else if (Date.now() > deadline) {
            reject(new Error("the editor did not become idle within 15 s"));
          } else {
            setTimeout(attempt, 50);
          }
        };
        attempt();
      }),
  );
  await page
    .waitForFunction(
      () => !window.wp.data.select("core/editor").isSavingPost() && !window.wp.data.select("core/editor").isEditedPostDirty(),
      undefined,
      { timeout: 60_000 },
    )
    .catch(async (error) => {
      // What keeps the post from being saved: still saving, or edits that the save did not take.
      const state = await page.evaluate(async (postId) => {
        const editor = window.wp.data.select("core/editor");
        const stored = await window.wp.apiFetch({ path: `/wp/v2/posts/${postId}?context=edit` });
        return {
          saving: editor.isSavingPost(),
          dirty: editor.isEditedPostDirty(),
          dirtyRecords: window.wp.data
            .select("core")
            .__experimentalGetDirtyEntityRecords()
            .map((record) => `${record.kind}/${record.name}/${record.key}`),
          failed: editor.didPostSaveRequestFail(),
          edits: Object.keys(editor.getPostEdits()),
          storedContent: stored.content.raw,
          editedContent: editor.getEditedPostContent(),
          storedStatus: stored.status,
        };
      }, id);
      throw new Error(`the post was not saved within 60 s: ${JSON.stringify(state)} (${error.message.split("\n")[0]})`);
    });
  return page.evaluate(async (postId) => {
    const post = await window.wp.apiFetch({ path: `/wp/v2/posts/${postId}?context=edit` });
    return { content: post.content.raw, link: post.link, status: post.status };
  }, id);
}

async function publish() {
  return page.evaluate(() => {
    window.wp.data.dispatch("core/editor").editPost({ status: "publish" });
    return window.wp.data.select("core/editor").getCurrentPostId();
  });
}

/** The public page's HTML as WordPress sent it, without the whitespace between tags. */
async function publicPage(link) {
  const response = await page.goto(link, { waitUntil: "domcontentloaded" });
  assert.equal(response?.status(), 200);
  return (await response.text()).replace(/>\s+</g, "><");
}

/** Fill each paragraph `ids` names with the text at its index, as an author's typing stores it. */
async function fill(paragraphIds, texts) {
  await page.evaluate(
    ({ idList, textList }) => {
      idList.forEach((id, index) => window.wp.data.dispatch("core/block-editor").updateBlockAttributes(id, { content: textList[index] }));
    },
    { idList: paragraphIds, textList: texts },
  );
}

/** The classes and the computed layout of the element `selector` in the editor canvas. */
function canvasElement(selector) {
  return page.evaluate((query) => {
    const doc = document.querySelector('iframe[name="editor-canvas"]').contentDocument;
    const element = doc.querySelector(query);
    const style = doc.defaultView.getComputedStyle(element);
    return { classes: [...element.classList], display: style.display, flexWrap: style.flexWrap, justifyContent: style.justifyContent };
  }, selector);
}

/** The block inspector for the block `clientId`, with its tab `tab` open when the inspector has tabs. */
async function inspector(clientId, tab) {
  await select(clientId);
  await page.evaluate(() => window.wp.data.dispatch("core/edit-post").openGeneralSidebar("edit-post/block"));
  const panel = page.locator(".block-editor-block-inspector");
  await panel.waitFor({ state: "visible", timeout: 15_000 });
  const tabButton = panel.getByRole("tab", { name: tab, exact: true });
  if ((await tabButton.count()) > 0) {
    await tabButton.click();
  }
  return panel;
}

/** Open the panel `title` of the inspector when it is closed. */
async function openPanel(panel, title) {
  const toggle = panel.getByRole("button", { name: title, exact: true });
  await toggle.waitFor({ state: "visible", timeout: 15_000 });
  if ((await toggle.getAttribute("aria-expanded")) === "false") {
    await toggle.click();
  }
}

/** The accessible names of the inputs and buttons inside the spacing control whose legend is `legend`. */
function spacingControlNames(legend) {
  return page.evaluate((title) => {
    const fieldset = [...document.querySelectorAll(".block-editor-block-inspector fieldset")].find(
      (element) => element.querySelector("legend")?.textContent.trim() === title,
    );
    if (fieldset === undefined) {
      return null;
    }
    return [...fieldset.querySelectorAll("input, button, [role=slider]")].map(
      (element) => element.getAttribute("aria-label") ?? element.labels?.[0]?.textContent ?? "",
    );
  }, legend);
}

// The post: a row, a gallery and a box, each picked in the inserter at the end of the post.
await openEditor("/wp-admin/post-new.php");
await canvas.getByRole("textbox", { name: "Add title" }).fill("Typed supports");
for (const title of ["Flex row", "Grid gallery", "Spaced box", "Styled badge", "Styled badge"]) {
  await page.evaluate(() => window.wp.data.dispatch("core/block-editor").clearSelectedBlock());
  await openInserter();
  await pick(title);
}
await holds([rowNode("", ""), galleryNode("", "", ""), boxNode(), badgeNode(), badgeNode()]);
const [[rowId, [[firstId], [secondId]]], [galleryId, [[aId], [bId], [cId]]], [boxId], [plainId], [framedId]] = await ids();
await fill([firstId, secondId, aId, bId, cId], ["One", "Two", "A", "B", "C"]);
await holds([rowNode("One", "Two"), galleryNode("A", "B", "C"), boxNode(), badgeNode(), badgeNode()]);

// The row: the flex layout's classes and styles on the row itself, which holds its blocks.
const rowInEditor = await canvasElement(`[data-block="${rowId}"]`);
assert.ok(rowInEditor.classes.includes("is-layout-flex") && rowInEditor.classes.includes("wp-block-typed-supports-row-is-layout-flex"), `row classes: ${rowInEditor.classes}`);
assert.ok(rowInEditor.classes.some((name) => /^wp-container-typed-supports-row-is-layout-\d+$/.test(name)), `row classes: ${rowInEditor.classes}`);
assert.deepEqual(
  { display: rowInEditor.display, flexWrap: rowInEditor.flexWrap, justifyContent: rowInEditor.justifyContent },
  { display: "flex", flexWrap: "nowrap", justifyContent: "center" },
);
const rowPanel = await inspector(rowId, "Settings");
await openPanel(rowPanel, "Layout");
const rowControls = {
  justification: await rowPanel.getByText("Justification", { exact: true }).count(),
  orientation: await rowPanel.getByText("Orientation", { exact: true }).count(),
  wrap: await rowPanel.getByLabel("Allow to wrap to multiple lines").isChecked(),
};
assert.deepEqual(rowControls, { justification: 1, orientation: 0, wrap: false });

// The gallery: the grid layout's classes on the element that holds its blocks, not on the gallery's own element.
const galleryInEditor = await canvasElement(`[data-block="${galleryId}"] .gallery__items`);
assert.ok(galleryInEditor.classes.includes("is-layout-grid"), `gallery items classes: ${galleryInEditor.classes}`);
assert.equal(galleryInEditor.display, "grid");
assert.ok(!(await canvasElement(`[data-block="${galleryId}"]`)).classes.includes("is-layout-grid"), "the gallery's own element has the layout classes");
const galleryPanel = await inspector(galleryId, "Settings");
await openPanel(galleryPanel, "Layout");
const widths = await galleryPanel.getByLabel("Minimum column width").evaluateAll((inputs) => inputs.map((input) => input.value));
// 16rem, not the 12rem that the editor and WordPress take when the supports give none.
assert.ok(widths.includes("16"), `the minimum column width inputs hold ${JSON.stringify(widths)}`);

// The box: the Dimensions panel offers padding and margin, whose controls have only the sides the supports name.
const boxPanel = await inspector(boxId, "Styles");
await boxPanel.getByRole("button", { name: "Dimensions options" }).click();
const offered = await page.getByRole("menuitemcheckbox").allTextContents();
assert.ok(offered.some((text) => text.startsWith("Padding")) && offered.some((text) => text.startsWith("Margin")), `Dimensions offers ${JSON.stringify(offered)}`);
for (const item of ["Padding", "Margin"]) {
  const entry = page.getByRole("menuitemcheckbox").filter({ hasText: item });
  if ((await entry.getAttribute("aria-checked")) !== "true") {
    await entry.click();
  }
}
await page.keyboard.press("Escape");
const sides = { padding: await spacingControlNames("Padding"), margin: await spacingControlNames("Margin") };
for (const [support, names] of Object.entries(sides)) {
  assert.ok(Array.isArray(names) && names.length > 0, `the inspector shows no ${support} control: ${JSON.stringify(sides)}`);
  assert.ok(!names.some((name) => /left|right|horizontal/i.test(name)), `the ${support} control offers other sides: ${JSON.stringify(names)}`);
  assert.ok(names.some((name) => /top|bottom|vertical/i.test(name)), `the ${support} control offers no allowed side: ${JSON.stringify(names)}`);
}
// The spacing that those controls set, with the theme's spacing presets.
await page.evaluate(({ id, style }) => window.wp.data.dispatch("core/block-editor").updateBlockAttributes(id, { style }), { id: boxId, style: boxStyle });
await holds([rowNode("One", "Two"), galleryNode("A", "B", "C"), boxNode(boxStyle), badgeNode(), badgeNode()]);

// The badges: the Styles panel lists the block's styles by label, with the default one chosen while the block has no
// is-style- class (getActiveStyle); choosing the framed style adds is-style-framed (replaceActiveStyle in
// packages/block-editor/src/components/block-styles at the pinned Gutenberg).
/** The Styles panel's buttons, each with its label and whether it is the chosen style. */
function styleButtons(panel) {
  return panel
    .locator(".block-editor-block-styles__item")
    .evaluateAll((buttons) => buttons.map((button) => ({ label: button.textContent.trim(), chosen: button.getAttribute("aria-current") })));
}
const badgePanel = await inspector(framedId, "Styles");
await badgePanel.locator(".block-editor-block-styles__item").first().waitFor({ state: "visible", timeout: 15_000 });
const stylesBefore = await styleButtons(badgePanel);
assert.deepEqual(stylesBefore, [
  { label: "Plain", chosen: "true" },
  { label: "Framed", chosen: "false" },
]);
await badgePanel.locator(".block-editor-block-styles__item", { hasText: "Framed" }).click();
await holds([rowNode("One", "Two"), galleryNode("A", "B", "C"), boxNode(boxStyle), badgeNode(), badgeNode("is-style-framed")]);
const stylesAfter = await styleButtons(badgePanel);
assert.deepEqual(stylesAfter, [
  { label: "Plain", chosen: "false" },
  { label: "Framed", chosen: "true" },
]);
const badgeClasses = {
  plain: (await canvasElement(`[data-block="${plainId}"]`)).classes.filter((name) => name.startsWith("is-style-")),
  framed: (await canvasElement(`[data-block="${framedId}"]`)).classes.filter((name) => name.startsWith("is-style-")),
};
// The editor's element also carries is-style-framed-<clientId>: the block style variation hook adds it for every block
// with a registered style's class, to scope theme.json variation styles (useBlockProps in
// packages/block-editor/src/hooks/block-style-variation.js); it is not stored.
assert.deepEqual(badgeClasses, { plain: [], framed: ["is-style-framed", `is-style-framed-${framedId}`] });

// The panels: block variations, as the pinned Gutenberg offers them. The inserter lists the variations of the inserter
// scope, a variation without scope among them, and not the block itself, which the default variation replaces
// (getInserterItems); inserting one gives the block its attributes and creates its inner blocks (getItemFromVariation).
// The editor's blocks store holds the three variations of block.json, in its order.
const registeredVariations = await page.evaluate(
  (name) => (window.wp.data.select("core/blocks").getBlockVariations(name) ?? []).map((variation) => variation.name),
  panel,
);
assert.deepEqual(registeredVariations, ["note", "warning", "quiet"]);
/**
	The panel items of the open inserter's list, in its order (the titles of the panel's variations and of the block
	itself), once the list holds every title of `present` and, when it is given, not `absent`. The list renders its
	categories one after another (useAsyncList in BlockTypesTab), so a title of the first category is there before the
	Design category, which holds the panels.
**/
async function listedPanels(present, absent) {
  const titles = () =>
    page.evaluate(() => [...document.querySelectorAll(".block-editor-block-types-list__item-title")].map((title) => title.textContent.trim()));
  const ready = (listed) => present.every((title) => listed.includes(title)) && (absent === undefined || !listed.includes(absent));
  await page
    .waitForFunction(
      ([want, without]) => {
        const listed = [...document.querySelectorAll(".block-editor-block-types-list__item-title")].map((title) => title.textContent.trim());
        return want.every((title) => listed.includes(title)) && (without === null || !listed.includes(without));
      },
      [present, absent ?? null],
      { timeout: 15_000 },
    )
    .catch(() => undefined);
  const listed = await titles();
  assert.ok(ready(listed), `the inserter lists ${JSON.stringify(listed)}`);
  return listed.filter((title) => [...panelTitles, "Varied panel"].includes(title));
}
await page.evaluate(() => window.wp.data.dispatch("core/block-editor").clearSelectedBlock());
await openInserter();
// Without a search the inserter lists every block it may insert here, the panel's items in the Design category, which
// it renders at once: had it listed the block or another variation, it would be there with them.
await search.fill("");
const browsedPanels = await listedPanels(["Paragraph", "Note panel", "Warning panel"]);
// A search matches a variation by its title (getItemSearchRank); WordPress's paragraph does not match "panel".
await search.fill("panel");
const searchedPanels = await listedPanels(["Note panel", "Warning panel"], "Paragraph");
const inserterPanels = { browsed: browsedPanels, searched: searchedPanels };
assert.deepEqual(inserterPanels, { browsed: ["Note panel", "Warning panel"], searched: ["Note panel", "Warning panel"] });
await pick("Note panel");
await page.evaluate(() => window.wp.data.dispatch("core/block-editor").clearSelectedBlock());
await openInserter();
await pick("Warning panel");
const before = [rowNode("One", "Two"), galleryNode("A", "B", "C"), boxNode(boxStyle), badgeNode(), badgeNode("is-style-framed")];
await holds([...before, panelNode(1, "note", [paragraphNode("")]), panelNode(2, "warning", [headingNode(), paragraphNode("")])]);
const [, , , , , [notePanelId, [[noteParagraphId]]], [warningPanelId, [, [warningParagraphId]]]] = await ids();
await fill([noteParagraphId, warningParagraphId], ["Note", "Careful"]);
await holds([...before, panelNode(1, "note", [paragraphNode("Note")]), panelNode(2, "warning", [headingNode(), paragraphNode("Careful")])]);

/**
	The block toolbar's switcher for the block `clientId`: its label, the title of the active variation, which is the
	one whose isActive attributes the block has (getActiveBlockVariation, useBlockDisplayTitle), and the items of `titles`
	that its menu offers: for the panels, the variations of the transform scope but the active one
	(useBlockVariationTransforms); for the transforms, the blocks it may become (getPossibleBlockTransformations).
	The menu stays open.
**/
async function switcher(clientId, titles = panelTitles) {
  await select(clientId);
  return openSwitcher(titles);
}
/** The switcher of the blocks selected now, opened, as `switcher` reads it. */
async function openSwitcher(titles) {
  const toggle = page.locator(".block-editor-block-toolbar .block-editor-block-switcher").getByRole("button").first();
  await toggle.waitFor({ state: "visible", timeout: 15_000 });
  const label = await toggle.getAttribute("aria-label");
  await toggle.click();
  const menu = page.locator(".block-editor-block-switcher__popover");
  await menu.getByRole("menuitem").first().waitFor({ state: "visible", timeout: 15_000 });
  const offered = (await menu.getByRole("menuitem").allTextContents()).map((text) => text.trim()).filter((text) => titles.includes(text));
  return { label, offered, menu };
}
/**
	Closes the switcher's menu. Escape closes a popover only while focus is inside it, and focus may not have moved there yet
	when the menu items have been read, so the first item is focused before Escape is pressed (wordpresshx-wnc).
**/
async function closeSwitcher(menu) {
  await menu.getByRole("menuitem").first().focus();
  await page.keyboard.press("Escape");
  await menu.waitFor({ state: "hidden", timeout: 15_000 });
}
const noteSwitcher = await switcher(notePanelId);
const switchers = [{ label: noteSwitcher.label, offered: noteSwitcher.offered }];
assert.deepEqual(switchers[0], { label: "Note panel", offered: ["Warning panel", "Quiet panel"] });
// Choosing a variation there sets its attributes and leaves the blocks the panel holds.
// The item is found by its text, as an option of the inserter is (pick): its Dashicon's glyph starts its name.
await noteSwitcher.menu.getByRole("menuitem").filter({ hasText: whole("Quiet panel") }).click();
await holds([...before, panelNode(1, "quiet", [paragraphNode("Note")]), panelNode(2, "warning", [headingNode(), paragraphNode("Careful")])]);
for (const [clientId, expected] of [
  [notePanelId, { label: "Quiet panel", offered: ["Warning panel"] }],
  [warningPanelId, { label: "Warning panel", offered: ["Quiet panel"] }],
]) {
  const open = await switcher(clientId);
  switchers.push({ label: open.label, offered: open.offered });
  assert.deepEqual(switchers[switchers.length - 1], expected);
  await closeSwitcher(open.menu);
}

// Block transforms. Two labels, at the end of the post.
const quiet = panelNode(1, "quiet", [paragraphNode("Note")]);
const warning = panelNode(2, "warning", [headingNode(), paragraphNode("Careful")]);
for (let added = 0; added < 2; added += 1) {
  await page.evaluate(() => window.wp.data.dispatch("core/block-editor").clearSelectedBlock());
  await openInserter();
  await pick("Label");
}
await holds([...before, quiet, warning, labelNode("label"), labelNode("label")]);
const [, , , , , , , [redLabelId], [blueLabelId]] = await ids();
await page.evaluate(
  ([red, blue]) => {
    const { updateBlockAttributes } = window.wp.data.dispatch("core/block-editor");
    updateBlockAttributes(red, { label: "red" });
    updateBlockAttributes(blue, { label: "blue" });
  },
  [redLabelId, blueLabelId],
);
await holds([...before, quiet, warning, labelNode("red"), labelNode("blue")]);
// One label, and both labels: the list's `from` transform, which merges one or more. One label becomes a list of its
// label, and undo gives the label back.
const oneLabel = await switcher(redLabelId, transformTitles);
await oneLabel.menu.getByRole("menuitem").filter({ hasText: whole("Label list") }).click();
await holds([...before, quiet, warning, labelListNode(["red"]), labelNode("blue")]);
const undo = page.getByRole("button", { name: "Undo", exact: true });
const redo = page.getByRole("button", { name: "Redo", exact: true });
await undo.click();
await holds([...before, quiet, warning, labelNode("red"), labelNode("blue")]);
await page.evaluate(([red, blue]) => window.wp.data.dispatch("core/block-editor").multiSelect(red, blue), [redLabelId, blueLabelId]);
const bothLabels = await openSwitcher(transformTitles);
await bothLabels.menu.getByRole("menuitem").filter({ hasText: whole("Label list") }).click();
await holds([...before, quiet, warning, labelListNode(["red", "blue"])]);
// Undo gives the labels back, as they were; redo the list.
await undo.click();
await holds([...before, quiet, warning, labelNode("red"), labelNode("blue")]);
await redo.click();
await holds([...before, quiet, warning, labelListNode(["red", "blue"])]);
// The label's `from` transform: the list becomes a label of its first label; undo gives the list back.
const [, , , , , , , [listId]] = await ids();
const listToLabel = await switcher(listId, transformTitles);
await listToLabel.menu.getByRole("menuitem").filter({ hasText: whole("Label") }).click();
await holds([...before, quiet, warning, labelNode("red")]);
await undo.click();
await holds([...before, quiet, warning, labelListNode(["red", "blue"])]);
// The panel's `to` transform: a frame of its tone that keeps its blocks.
const panelToFrame = await switcher(warningPanelId, transformTitles);
await panelToFrame.menu.getByRole("menuitem").filter({ hasText: whole("Frame") }).click();
const transformed = [...before, quiet, frameNode("warning", [headingNode(), paragraphNode("Careful")]), labelListNode(["red", "blue"])];
await holds(transformed);
const transforms = { oneLabel: oneLabel.offered, bothLabels: bothLabels.offered, list: listToLabel.offered, panel: panelToFrame.offered };
assert.deepEqual(transforms, { oneLabel: ["Label list"], bothLabels: ["Label list"], list: ["Label"], panel: ["Frame"] });

const postId = await publish();
const post = await save(postId);
assert.equal(
  post.content,
  `${rowContent}\n\n${galleryContent}\n\n${boxContent}\n\n${plainBadge}\n\n${framedBadge}\n\n${quietPanel}\n\n${warningFrame}\n\n${redBlueList}`,
);
await openEditor(`/wp-admin/post.php?post=${postId}&action=edit`);
await holds(transformed);

// The public page.
const html = await publicPage(post.link);
const front = await page.evaluate(() => {
  const describe = (element) => {
    const style = getComputedStyle(element);
    return { classes: [...element.classList], display: style.display, flexWrap: style.flexWrap, justifyContent: style.justifyContent };
  };
  return {
    row: describe(document.querySelector(".wp-block-typed-supports-row")),
    gallery: describe(document.querySelector(".wp-block-typed-supports-gallery")),
    galleryItems: describe(document.querySelector(".wp-block-typed-supports-gallery .gallery__items")),
  };
});
const rowContainer = front.row.classes.find((name) => /^wp-container-typed-supports-row-is-layout-[0-9a-f]{8}$/.test(name));
assert.deepEqual(front.row.classes, ["wp-block-typed-supports-row", "row", "is-layout-flex", rowContainer, "wp-block-typed-supports-row-is-layout-flex"]);
/** The rules of the page's styles for the class `name`, for a failure message. */
const rulesOf = (name) =>
  JSON.stringify([...html.matchAll(new RegExp(name, "g"))].map((match) => html.slice(Math.max(0, match.index - 200), match.index + 300)));
// SCRIPT_DEBUG is on, so wp_enqueue_stored_styles prints the block supports' rules prettified (WP_Style_Engine_CSS_Rule::get_css).
assert.ok(html.includes(`.${rowContainer} {\n\tflex-wrap: nowrap;\n\tjustify-content: center;\n}`), `the page lacks the row's layout rule: ${rulesOf(rowContainer)}`);
assert.deepEqual(
  { display: front.row.display, flexWrap: front.row.flexWrap, justifyContent: front.row.justifyContent },
  { display: "flex", flexWrap: "nowrap", justifyContent: "center" },
);
const galleryContainer = front.galleryItems.classes.find((name) => /^wp-container-typed-supports-gallery-is-layout-[0-9a-f]{8}$/.test(name));
assert.deepEqual(front.galleryItems.classes, ["gallery__items", "is-layout-grid", galleryContainer, "wp-block-typed-supports-gallery-is-layout-grid"]);
assert.deepEqual(front.gallery.classes, ["wp-block-typed-supports-gallery", "gallery"]);
assert.equal(front.galleryItems.display, "grid");
assert.ok(
  html.includes(`.${galleryContainer} {\n\tgrid-template-columns: repeat(auto-fill, minmax(min(16rem, 100%), 1fr));\n\tcontainer-type: inline-size;\n}`),
  `the page lacks the gallery's layout rule: ${rulesOf(galleryContainer)}`,
);
assert.ok(html.includes(boxHtml), `the page lacks the box: ${html.match(/<p class="wp-block-typed-supports-box[^>]*>/)}`);
const pageBadges = html.match(/<span class="wp-block-typed-supports-badge[^"]*">Badge<\/span>/g);
assert.deepEqual(pageBadges, ['<span class="wp-block-typed-supports-badge badge">Badge</span>', framedBadgeHtml]);
const pagePanels = html.match(/<div class="wp-block-typed-supports-panel[^"]*">.*?<\/div>/g);
assert.deepEqual(pagePanels, ['<div class="wp-block-typed-supports-panel panel"><p class="wp-block-paragraph">Note</p></div>']);
const pageTransformed = {
  frames: html.match(/<div class="wp-block-typed-supports-frame[^"]*">.*?<\/div>/g),
  lists: html.match(/<p class="wp-block-typed-supports-label-list[^"]*">.*?<\/p>/g),
};
assert.deepEqual(pageTransformed, {
  frames: ['<div class="wp-block-typed-supports-frame frame"><h2 class="wp-block-heading"></h2><p class="wp-block-paragraph">Careful</p></div>'],
  lists: ['<p class="wp-block-typed-supports-label-list label-list">red, blue</p>'],
});

assert.deepEqual(pageErrors, [], "the editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-plugin-block-supports-editor-v1",
    content: post.content,
    rowControls,
    galleryWidths: widths,
    spacingControls: sides,
    styles: { before: stylesBefore, after: stylesAfter, classes: badgeClasses },
    variations: { inserter: inserterPanels, switchers },
    transforms,
    rowContainer,
    galleryContainer,
    outcome: "passed",
  })}\n`,
);
