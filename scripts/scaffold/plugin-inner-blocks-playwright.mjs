// Blocks that hold blocks, in WordPress 7.0's editor: the nested-cards plugin
// (packages/cli/test/plugin-inner-blocks), whose shelf is dynamic.
//
// WordPress 7.0's inserter lists the blocks that it can place after the
// selection or at the closest place up the tree that admits them, and puts a
// picked block there (useBlockTypesState and getClosestAllowedInsertionPoint
// in @wordpress/block-editor). So where a picked block lands, and which
// blocks a search lists, show the rules.
//
// 1. A card list through the inserter: it starts with the two cards of its
//    template, the second holding a badge. With its second card selected, a card picked in the inserter
//    goes into the list, and a card note goes after the list, at the root
//    (the list's allowedBlocks is empty, so it admits only the blocks whose
//    parent names it: cards). A shelf inside the third card shows its title
//    and updates when the title changes. A paragraph inside the
//    third card, then a badge after it through the inserter: two levels below
//    the list, where the badge's ancestor admits it; the editor's Undo and
//    Redo buttons take the badge out and put it back. With the list selected,
//    or a card in it, the inserter does not list the badge at all; the
//    editor's own rule (canInsertBlockType) agrees, also for a group at the
//    root. Publish, read the stored post, reload, read the public page;
//    duplicate the list, save and read again. Copy the third card and paste
//    it: over the second list, at the root, the editor refuses it; over the
//    second list's first card, the copy takes that card's place, with its
//    paragraph and badge. Save and read again.
// 2. A card pair through the inserter: the two cards of its template, locked
//    (templateLock: All): nothing can be inserted, moved or removed (with a
//    card of the pair selected, the inserter lists no card), but a card's
//    title can change. A shelf after it, whose template gives one paragraph and
//    whose allowedBlocks is WordPress's paragraph: a heading picked with the
//    shelf's paragraph selected goes after the shelf; a paragraph picked there
//    goes into the shelf, and the editor's Undo and Redo buttons take it out
//    and put it back. The shelf is a dynamic block, which saves only its
//    paragraphs (InnerBlocks.Content), and the server renders it around them.
//    Publish, read, reload (every block valid, no invalid-content warning),
//    read the public page, where the shelf's render function prints the
//    paragraphs that WordPress rendered (BlockContent).
// 3. A post stored with a card note inside a card list, which its
//    allowedBlocks leaves out: WordPress keeps the note when it opens the
//    post (the parser does not apply allowedBlocks), though the inserter
//    would not offer it, and the card list saves it again after it changes. A post stored with a card pair whose left
//    card holds a paragraph: the locked template applies again when the
//    editor opens it, and keeps the paragraph, because its entries give the
//    cards no inner blocks (an empty list would remove them).
// 4. A post stored with the card list's earlier form, a div: the editor
//    opens it as valid through the deprecation, with its card. WordPress
//    keeps a post's stored HTML until one of its blocks changes, so the card's
//    title changes through its edit view, and the post then stores the ul
//    form.
//
// Expected values are written by hand from Gutenberg's serializer
// (packages/blocks/src/api/serializer.js at the pinned commit): a block is
// `<!-- wp:name attributes -->\n` + its HTML + `\n<!-- /wp:name -->`, with only
// the attributes that differ from their defaults; inner blocks are joined by
// "\n\n" where useInnerBlocksProps.save puts them; core blocks lose `core/`.
// useBlockProps.save puts the generated class first. A dynamic block saves
// only its inner blocks, so its comment holds them and no HTML of its own
// (getCommentDelimitedContent). On the public page, WordPress prints a static
// block's saved HTML, a dynamic block's render output with the generated class
// after the root's own (get_block_wrapper_attributes, as the render adapter
// adds it), and adds wp-block-paragraph to a paragraph
// (block_core_paragraph_add_class); the page is compared with whitespace
// between tags removed.
//
// test-plugin-inner-blocks.py turns on SCRIPT_DEBUG for this run, so React's
// development build reports its warnings; the console must stay free of
// errors and warnings.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [baseUrl, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.ok(evidencePath, "evidence path is required");

const list = "nested-cards/card-list";
const card = "nested-cards/card";
const badge = "nested-cards/badge";
const pair = "nested-cards/card-pair";
const shelf = "nested-cards/shelf";
const note = "nested-cards/note";

const cardHtml = (title, body = "") =>
  `<li class="wp-block-nested-cards-card card"><h3 class="card__title">${title}</h3><div class="card__body">${body}</div></li>`;
const cardBlock = (title, body = "") => `<!-- wp:nested-cards/card {"title":"${title}"} -->\n${cardHtml(title, body)}\n<!-- /wp:nested-cards/card -->`;
const listOpen = '<ul class="wp-block-nested-cards-card-list card-list card-list--plain">';
const listBlock = (inner) => `<!-- wp:nested-cards/card-list -->\n${listOpen}${inner.join("\n\n")}</ul>\n<!-- /wp:nested-cards/card-list -->`;
const paragraphBlock = (text) => `<!-- wp:paragraph -->\n<p>${text}</p>\n<!-- /wp:paragraph -->`;
const badgeHtml = '<span class="wp-block-nested-cards-badge badge">New</span>';
const badgeBlock = `<!-- wp:nested-cards/badge -->\n${badgeHtml}\n<!-- /wp:nested-cards/badge -->`;
const noteBlock = '<!-- wp:nested-cards/note -->\n<p class="wp-block-nested-cards-note note">Note</p>\n<!-- /wp:nested-cards/note -->';

const listContent = listBlock([
  cardBlock("First card"),
  cardBlock("Second card", badgeBlock),
  cardBlock("Third card", `${paragraphBlock("Card text")}\n\n${badgeBlock}`),
]);
const listPage =
  listOpen +
  cardHtml("First card") +
  cardHtml("Second card", badgeHtml) +
  cardHtml("Third card", `<p class="wp-block-paragraph">Card text</p>${badgeHtml}`) +
  "</ul>";
const pairContent =
  '<!-- wp:nested-cards/card-pair -->\n<section class="wp-block-nested-cards-card-pair card-pair"><h2>Compare</h2><ul class="card-pair__cards">' +
  `${cardBlock("Left side")}\n\n${cardBlock("Right")}</ul></section>\n<!-- /wp:nested-cards/card-pair -->`;
const pairPage =
  '<section class="wp-block-nested-cards-card-pair card-pair"><h2>Compare</h2><ul class="card-pair__cards">' +
  `${cardHtml("Left side")}${cardHtml("Right")}</ul></section>`;
const shelfContent = `<!-- wp:nested-cards/shelf -->\n${paragraphBlock("Shelf text")}\n\n${paragraphBlock("More text")}\n<!-- /wp:nested-cards/shelf -->`;
const shelfPage =
  '<section class="shelf wp-block-nested-cards-shelf"><h2>Reading</h2><div class="shelf__items">' +
  '<p class="wp-block-paragraph">Shelf text</p><p class="wp-block-paragraph">More text</p></div></section>';
const seededContent = listBlock([noteBlock]);
const keptNoteContent = listBlock([
  '<!-- wp:nested-cards/note {"text":"Kept note"} -->\n<p class="wp-block-nested-cards-note note">Kept note</p>\n<!-- /wp:nested-cards/note -->',
]);
const storedPairContent =
  '<!-- wp:nested-cards/card-pair -->\n<section class="wp-block-nested-cards-card-pair card-pair"><h2>Compare</h2><ul class="card-pair__cards">' +
  `${cardBlock("Left", paragraphBlock("Kept text"))}\n\n${cardBlock("Right")}</ul></section>\n<!-- /wp:nested-cards/card-pair -->`;
const oldListContent =
  `<!-- wp:nested-cards/card-list -->\n<div class="wp-block-nested-cards-card-list card-list card-list--plain">${cardBlock("Old card")}</div>\n` +
  "<!-- /wp:nested-cards/card-list -->";
const migratedContent = listBlock([cardBlock("Migrated card")]);

const cardNode = (title, inner = []) => ({ name: card, attributes: { title }, inner });
const listNode = (inner) => ({ name: list, attributes: { tone: "plain" }, inner });
const paragraphNode = (content) => ({ name: "core/paragraph", attributes: { content }, inner: [] });
const badgeNode = { name: badge, attributes: { label: "New" }, inner: [] };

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
  await page.waitForFunction((name) => window.wp?.blocks?.getBlockType(name) !== undefined, list, { timeout: 60_000 });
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

/** Pick the block `title` in the open inserter: the first result of that name, as a search lists blocks before patterns. */
async function pick(title) {
  await search.fill("");
  await search.fill(title);
  const option = page.getByRole("option", { name: title, exact: true }).first();
  await option.waitFor({ state: "visible", timeout: 15_000 });
  await option.click();
}

/**
 * Search the open inserter for `title` and check that it lists no such block, once the search's results are shown:
 * `witness`, a block that it lists, while it no longer lists the paragraph of its browsing view; or, without a
 * witness, WordPress's "No results found." (InserterNoResults; the site runs without the block directory, whose panel
 * would otherwise search WordPress.org instead).
 */
async function notListed(title, witness) {
  await search.fill("");
  await search.fill(title);
  if (witness === undefined) {
    await page
      .getByText("No results found.")
      .waitFor({ state: "visible", timeout: 15_000 })
      .catch(async () => {
        const listed = await page.getByRole("option").allTextContents();
        const panel = await page.locator(".editor-inserter-sidebar").innerText().catch(() => "(no inserter)");
        await page.screenshot({ path: "inserter-search.png" }).catch(() => undefined);
        throw new Error(`searching the inserter for ${title} found ${JSON.stringify(listed)} in ${JSON.stringify(panel)}`);
      });
  } else {
    await page.getByRole("option", { name: witness, exact: true }).waitFor({ state: "visible", timeout: 15_000 });
    await page.getByRole("option", { name: "Paragraph", exact: true }).waitFor({ state: "hidden", timeout: 15_000 });
  }
  assert.equal(await page.getByRole("option", { name: title, exact: true }).count(), 0, `the inserter lists ${title}`);
}

async function remove(clientId) {
  await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").removeBlock(id, false), clientId);
}

/**
 * Send a `copy` or `paste` ClipboardEvent, with `data` on its clipboard, to the block `clientId`, selected as a whole
 * and focused, with no text selected, as after a click on its border. Returns whether the editor's clipboard handler
 * took the event, and the clipboard's markup and text after it.
 */
async function clipboard(type, clientId, data = {}) {
  // An initial position of null keeps the editor from moving the focus into the block's first text field.
  await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").selectBlock(id, null), clientId);
  await page.waitForFunction((id) => window.wp.data.select("core/block-editor").getSelectedBlockClientId() === id, clientId, {
    timeout: 15_000,
  });
  return page.evaluate(
    ({ eventType, id, transfer }) => {
      const doc = document.querySelector('iframe[name="editor-canvas"]').contentDocument;
      const element = doc.querySelector(`[data-block="${id}"]`);
      doc.getSelection()?.removeAllRanges();
      element.focus();
      if (doc.activeElement !== element) {
        throw new Error(`the block ${id} did not take the focus`);
      }
      const event = new ClipboardEvent(eventType, { bubbles: true, cancelable: true, clipboardData: new DataTransfer() });
      for (const [format, value] of Object.entries(transfer)) {
        event.clipboardData.setData(format, value);
      }
      element.dispatchEvent(event);
      return { handled: event.defaultPrevented, html: event.clipboardData.getData("text/html"), plain: event.clipboardData.getData("text/plain") };
    },
    { eventType: type, id: clientId, transfer: data },
  );
}

function canInsert(name, rootClientId) {
  return page.evaluate(
    ({ blockName, root }) => window.wp.data.select("core/block-editor").canInsertBlockType(blockName, root),
    { blockName: name, root: rootClientId },
  );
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

/** A post stored through the REST API as written, as an administrator may store any HTML. */
function stored(title, content) {
  return page.evaluate(
    async (data) => (await window.wp.apiFetch({ path: "/wp/v2/posts", method: "POST", data: { ...data, status: "publish" } })).id,
    { title, content },
  );
}

// 1. The card list.
await openEditor("/wp-admin/post-new.php");
await canvas.getByRole("textbox", { name: "Add title" }).fill("Card lists");
await openInserter();
await pick("Card list");
await holds([listNode([cardNode("First card"), cardNode("Second card", [badgeNode])])]);
const [[listId, [, [secondId]]]] = await ids();

// With the second card selected: a card note goes after the list, at the root; a card goes into the list.
await select(secondId);
await openInserter();
await pick("Card note");
const noteAfterList = { name: note, attributes: { text: "Note" }, inner: [] };
await holds([listNode([cardNode("First card"), cardNode("Second card", [badgeNode])]), noteAfterList]);
const [, [strayNoteId]] = await ids();
await remove(strayNoteId);
await select(secondId);
await openInserter();
await pick("Card");
await holds([listNode([cardNode("First card"), cardNode("Second card", [badgeNode]), cardNode("Untitled card")])]);
const [[, [, , [thirdId]]]] = await ids();
// The editor gives a nested shelf the current title of its card, including a change made after insertion.
const nestedShelfId = await page.evaluate(
  ({ root, name }) => {
    const paragraphs = ["Shelf text", "More text"].map((content) => window.wp.blocks.createBlock("core/paragraph", { content }));
    const child = window.wp.blocks.createBlock(name, {}, paragraphs);
    window.wp.data.dispatch("core/block-editor").insertBlock(child, 0, root);
    return child.clientId;
  },
  { root: thirdId, name: shelf },
);
const nestedShelf = canvas.locator(`[data-block="${nestedShelfId}"]`);
await nestedShelf.getByText("Untitled card", { exact: true }).waitFor();
await canvas.locator(`[data-block="${thirdId}"] textarea[aria-label="Card title"]`).fill("Third card");
await nestedShelf.getByText("Third card", { exact: true }).waitFor();
// Even while the new title is visible, the shelf stores only its paragraphs, just like the standalone shelf.
const nestedShelfContent = await page.evaluate((id) => {
  const child = window.wp.data.select("core/block-editor").getBlock(id);
  return window.wp.blocks.serialize([child]);
}, nestedShelfId);
assert.equal(nestedShelfContent, shelfContent);
await remove(nestedShelfId);

await page.evaluate((root) => {
  const paragraph = window.wp.blocks.createBlock("core/paragraph", { content: "Card text" });
  window.wp.data.dispatch("core/block-editor").insertBlock(paragraph, 0, root);
}, thirdId);
await openInserter();
await pick("Badge");
const withBadge = [
  listNode([cardNode("First card"), cardNode("Second card", [badgeNode]), cardNode("Third card", [paragraphNode("Card text"), badgeNode])]),
];
await holds(withBadge);
const undo = page.getByRole("button", { name: "Undo", exact: true });
const redo = page.getByRole("button", { name: "Redo", exact: true });
await undo.click();
await holds([listNode([cardNode("First card"), cardNode("Second card", [badgeNode]), cardNode("Third card", [paragraphNode("Card text")])])]);
await redo.click();
await holds(withBadge);

// With the list selected, or a card in it, no place admits the badge: neither the list nor the root.
await select(listId);
await openInserter();
await notListed("Badge");
await select(secondId);
await openInserter();
await notListed("Badge");
await holds(withBadge);
const groupId = await page.evaluate(() => {
  const group = window.wp.blocks.createBlock("core/group");
  window.wp.data.dispatch("core/block-editor").insertBlock(group, undefined, undefined, false);
  return group.clientId;
});
const rules = {
  cardInList: await canInsert(card, listId),
  noteInList: await canInsert(note, listId),
  paragraphInList: await canInsert("core/paragraph", listId),
  cardAtRoot: await canInsert(card, ""),
  listAtRoot: await canInsert(list, ""),
  badgeAtRoot: await canInsert(badge, ""),
  badgeInList: await canInsert(badge, listId),
  badgeInCard: await canInsert(badge, thirdId),
  badgeInGroup: await canInsert(badge, groupId),
};
// The list's allowedBlocks is empty, so only a block whose parent names the list goes in: a card, whose parent is the
// list or the pair. The badge's ancestor is the list, which a block directly in the list would satisfy, but the badge's
// parent does not name the list, so the list does not admit it there.
assert.deepEqual(rules, {
  cardInList: true,
  noteInList: false,
  paragraphInList: false,
  cardAtRoot: false,
  listAtRoot: true,
  badgeAtRoot: false,
  badgeInList: false,
  badgeInCard: true,
  badgeInGroup: false,
});
await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").removeBlock(id, false), groupId);
await holds(withBadge);

const listPostId = await publish();
const listPost = await save(listPostId);
assert.equal(listPost.status, "publish");
assert.equal(listPost.content, listContent);
await openEditor(`/wp-admin/post.php?post=${listPostId}&action=edit`);
await holds(withBadge);
const listPublic = await publicPage(listPost.link);
assert.ok(listPublic.includes(listPage), `the public page lacks the card list: ${listPublic.match(/<ul class="wp-block-nested-cards[\s\S]*?<\/ul>/g)}`);

// Duplicate the list through the editor store's duplicateBlocks, the action that the block's Duplicate menu item calls.
await openEditor(`/wp-admin/post.php?post=${listPostId}&action=edit`);
const [[reloadedListId]] = await ids();
await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").duplicateBlocks([id]), reloadedListId);
await holds([withBadge[0], withBadge[0]]);
const duplicated = await save(listPostId);
assert.equal(duplicated.content, `${listContent}\n\n${listContent}`);
assert.equal((await publicPage(duplicated.link)).split(listPage).length - 1, 2, "the public page does not show the list twice");

// Copy and paste. The test sends the clipboard events as Gutenberg's own end-to-end tests do (pressKeys in
// @wordpress/e2e-test-utils-playwright), since a headless browser's shortcuts do not reach a real clipboard: a
// ClipboardEvent with its own DataTransfer, sent to the focused block, which the editor's clipboard handler
// (useClipboardHandler in writing-flow) reads and writes. A selected block copies as its serialized markup; a paste
// over a selected block replaces it (replaceBlocks), which does nothing where the pasted block may not go.
await openEditor(`/wp-admin/post.php?post=${listPostId}&action=edit`);
const [[, [, , [copiedCardId]]], [secondListId, [[replacedCardId]]]] = await ids();
const secondCardBlock = cardBlock("Second card", badgeBlock);
const thirdCardBlock = cardBlock("Third card", `${paragraphBlock("Card text")}\n\n${badgeBlock}`);
const copied = await clipboard("copy", copiedCardId);
assert.equal(copied.handled, true);
assert.equal(copied.html, thirdCardBlock);
const pasted = { "text/plain": copied.plain, "text/html": copied.html };
assert.equal((await clipboard("paste", secondListId, pasted)).handled, true);
await holds([withBadge[0], withBadge[0]]);
assert.equal((await clipboard("paste", replacedCardId, pasted)).handled, true);
const thirdCardNode = withBadge[0].inner[2];
await holds([withBadge[0], listNode([thirdCardNode, withBadge[0].inner[1], thirdCardNode])]);
const pastedPost = await save(listPostId);
assert.equal(pastedPost.content, `${listContent}\n\n${listBlock([thirdCardBlock, secondCardBlock, thirdCardBlock])}`);

// 2. The card pair and the shelf.
await openEditor("/wp-admin/post-new.php");
await canvas.getByRole("textbox", { name: "Add title" }).fill("A pair and a shelf");
await openInserter();
await pick("Card pair");
const pairNode = (left) => ({ name: pair, attributes: { heading: "Compare" }, inner: [cardNode(left), cardNode("Right")] });
await holds([pairNode("Left")]);
const [[pairId, [[leftId]]]] = await ids();
const locked = await page.evaluate(
  ({ pairClientId, leftClientId, cardName }) => {
    const editor = window.wp.data.select("core/block-editor");
    return {
      templateLock: editor.getTemplateLock(pairClientId),
      canInsertCard: editor.canInsertBlockType(cardName, pairClientId),
      canRemoveCard: editor.canRemoveBlock(leftClientId),
      canMoveCard: editor.canMoveBlock(leftClientId),
    };
  },
  { pairClientId: pairId, leftClientId: leftId, cardName: card },
);
assert.deepEqual(locked, { templateLock: "all", canInsertCard: false, canRemoveCard: false, canMoveCard: false });
// With a card of the pair selected, no card is listed: the pair is locked, and the root does not admit a card.
await select(leftId);
await openInserter();
await notListed("Card", "Card list");
await holds([pairNode("Left")]);
// The lock leaves the cards' content: the left card's title changes through its edit view.
await canvas.locator(`[data-block="${leftId}"] textarea[aria-label="Card title"]`).fill("Left side");
await holds([pairNode("Left side")]);

await select(pairId);
await openInserter();
await pick("Shelf");
const shelfNode = (...texts) => ({ name: shelf, attributes: { heading: "Reading" }, inner: texts.map(paragraphNode) });
await holds([pairNode("Left side"), shelfNode("")]);
const [, [shelfId, [[shelfParagraphId]]]] = await ids();
// This shelf has no card ancestor. Its edit view sees the declared default.
await canvas.locator(`[data-block="${shelfId}"]`).getByText("No card", { exact: true }).waitFor();
await canvas.locator(`[data-block="${shelfParagraphId}"]`).click();
await page.keyboard.type("Shelf text");
await holds([pairNode("Left side"), shelfNode("Shelf text")]);
const shelfRules = {
  paragraph: await canInsert("core/paragraph", shelfId),
  heading: await canInsert("core/heading", shelfId),
  card: await canInsert(card, shelfId),
};
assert.deepEqual(shelfRules, { paragraph: true, heading: false, card: false });
// A heading picked with the shelf's paragraph selected goes after the shelf, which admits only paragraphs.
await select(shelfParagraphId);
await openInserter();
await pick("Heading");
await holds([pairNode("Left side"), shelfNode("Shelf text"), { name: "core/heading", attributes: {}, inner: [] }]);
const [, , [headingId]] = await ids();
await remove(headingId);
await holds([pairNode("Left side"), shelfNode("Shelf text")]);
// A paragraph picked with the shelf's paragraph selected goes into the shelf; Undo and Redo take it out and put it back.
await select(shelfParagraphId);
await openInserter();
await pick("Paragraph");
await holds([pairNode("Left side"), shelfNode("Shelf text", "")]);
await undo.click();
await holds([pairNode("Left side"), shelfNode("Shelf text")]);
await redo.click();
await holds([pairNode("Left side"), shelfNode("Shelf text", "")]);
const [, [, [, [secondShelfParagraphId]]]] = await ids();
await canvas.locator(`[data-block="${secondShelfParagraphId}"]`).click();
await page.keyboard.type("More text");
await holds([pairNode("Left side"), shelfNode("Shelf text", "More text")]);

const pairPostId = await publish();
const pairPost = await save(pairPostId);
assert.equal(pairPost.content, `${pairContent}\n\n${shelfContent}`);
await openEditor(`/wp-admin/post.php?post=${pairPostId}&action=edit`);
await holds([pairNode("Left side"), shelfNode("Shelf text", "More text")]);
// A block that does not match its save shows WordPress's warning (BlockInvalidWarning) in its place.
assert.equal(await canvas.locator(".block-editor-warning").count(), 0, "the editor shows an invalid-content warning");
const pairPublic = await publicPage(pairPost.link);
assert.ok(pairPublic.includes(pairPage) && pairPublic.includes(shelfPage), `the public page lacks the pair or the shelf: ${pairPublic.match(/<section class="wp-block-nested-cards[\s\S]*?<\/section>/g)}`);

// 3. A note stored inside a card list.
await openEditor("/wp-admin/post-new.php");
const seededId = await stored("Stored note", seededContent);
await openEditor(`/wp-admin/post.php?post=${seededId}&action=edit`);
await holds([listNode([{ name: note, attributes: { text: "Note" }, inner: [] }])]);
const [[seededListId]] = await ids();
const noteInsertable = await canInsert(note, seededListId);
assert.equal(noteInsertable, false);
// WordPress keeps a post's stored HTML until a block changes, so the note changes, and the card list's save writes it.
const [[, [[storedNoteId]]]] = await ids();
await page.evaluate((id) => window.wp.data.dispatch("core/block-editor").updateBlockAttributes(id, { text: "Kept note" }), storedNoteId);
await holds([listNode([{ name: note, attributes: { text: "Kept note" }, inner: [] }])]);
const seeded = await save(seededId);
assert.equal(seeded.content, keptNoteContent, "the card list did not save the note that its allowedBlocks leaves out");

// A card pair stored with a paragraph in its left card. The lock applies the template again when the editor opens it
// (useInnerBlockTemplateSync); the template's entries give the cards no inner blocks, so the paragraph stays.
const storedPairId = await stored("Stored card pair", storedPairContent);
await openEditor(`/wp-admin/post.php?post=${storedPairId}&action=edit`);
const storedPairNode = { name: pair, attributes: { heading: "Compare" }, inner: [cardNode("Left", [paragraphNode("Kept text")]), cardNode("Right")] };
await holds([storedPairNode]);
await page.evaluate(() => window.wp.data.dispatch("core/editor").editPost({ title: "Stored card pair, saved again" }));
const storedPair = await save(storedPairId);
assert.equal(storedPair.content, storedPairContent, "the locked template changed the stored card pair");

// 4. The card list's earlier form.
const oldId = await stored("Earlier card list", oldListContent);
await openEditor(`/wp-admin/post.php?post=${oldId}&action=edit`);
await holds([listNode([cardNode("Old card")])]);
const [[, [[oldCardId]]]] = await ids();
await canvas.locator(`[data-block="${oldCardId}"] textarea[aria-label="Card title"]`).fill("Migrated card");
await holds([listNode([cardNode("Migrated card")])]);
const migrated = await save(oldId);
assert.equal(migrated.content, migratedContent);

assert.deepEqual(pageErrors, [], "the editor raised page errors");
assert.deepEqual(consoleMessages, [], "the console logged errors or warnings");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-plugin-inner-blocks-editor-v1",
    listContent: listPost.content,
    rules,
    pairContent: pairPost.content,
    locked,
    shelfRules,
    nestedShelfContent,
    storedNote: { kept: true, refusedForNewInserts: !noteInsertable },
    storedPairContent: storedPair.content,
    migratedContent: migrated.content,
    outcome: "passed",
  })}\n`,
);
