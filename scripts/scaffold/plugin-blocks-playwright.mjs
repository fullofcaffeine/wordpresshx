// Insert the generated static block in the real WordPress editor, publish the
// post, reload it, and read the public page. Expected values below are written
// by hand from Gutenberg's serialization rules: a static block stores its
// saved HTML between block comments, and attributes read back from that HTML
// (source "text") are not repeated in the comment.
import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

const [baseUrl, blockName, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+(?::[0-9]+)?$/);
assert.equal(blockName, "typed-news/note");
assert.ok(evidencePath, "evidence path is required");

const message = "Typed in Haxe";
const savedMarkup =
  '<aside class="wp-block-typed-news-note typed-note"><p class="typed-note__message">Typed in Haxe</p></aside>';
const expectedContent = `<!-- wp:typed-news/note -->\n${savedMarkup}\n<!-- /wp:typed-news/note -->`;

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

await openEditor("/wp-admin/post-new.php");
const registered = await page.evaluate((name) => {
  const type = window.wp.blocks.getBlockType(name);
  const script = document.getElementById("wphx-typed-news-editor-js");
  return {
    title: type.title,
    category: type.category,
    attributes: Object.keys(type.attributes).sort(),
    editorScriptSrc: script ? script.getAttribute("src") : null,
  };
}, blockName);
// Title and category come from block.json through WordPress's server registration.
assert.equal(registered.title, "Typed note");
assert.equal(registered.category, "text");
assert.ok(registered.attributes.includes("message"), "block lost its message attribute");
assert.match(
  registered.editorScriptSrc ?? "",
  /\/wp-content\/plugins\/typed-news\/editor\/editor\.js\?ver=[0-9a-f]{20}$/,
);

const postId = await page.evaluate(
  async ({ name, text }) => {
    const block = window.wp.blocks.createBlock(name, { message: text });
    window.wp.data.dispatch("core/block-editor").resetBlocks([block]);
    window.wp.data
      .dispatch("core/editor")
      .editPost({ title: "Typed note post", status: "publish" });
    await window.wp.data.dispatch("core/editor").savePost();
    return window.wp.data.select("core/editor").getCurrentPostId();
  },
  { name: blockName, text: message },
);
await page.waitForFunction(
  () =>
    !window.wp.data.select("core/editor").isSavingPost() &&
    !window.wp.data.select("core/editor").isEditedPostDirty(),
  undefined,
  { timeout: 60_000 },
);
const persisted = await page.evaluate(async (id) => {
  const post = await window.wp.apiFetch({
    path: `/wp/v2/posts/${id}?context=edit`,
  });
  return { content: post.content.raw, link: post.link, status: post.status };
}, postId);
assert.equal(persisted.status, "publish");
assert.equal(persisted.content, expectedContent);

// Reopen the saved post: Gutenberg must parse the stored HTML back into a valid block.
await openEditor(`/wp-admin/post.php?post=${postId}&action=edit`);
const reloaded = await page.evaluate(() =>
  window.wp.data
    .select("core/block-editor")
    .getBlocks()
    .map((block) => ({
      name: block.name,
      isValid: block.isValid,
      message: block.attributes.message,
    })),
);
assert.deepEqual(reloaded, [{ name: blockName, isValid: true, message }]);

await page.goto(persisted.link, { waitUntil: "domcontentloaded" });
const frontEnd = await page.content();
assert.ok(frontEnd.includes(savedMarkup), "the public page lost the saved block markup");

assert.deepEqual(pageErrors, [], "editor raised page errors");
assert.deepEqual(consoleErrors, [], "editor logged console errors");
await browser.close();

fs.writeFileSync(
  evidencePath,
  `${JSON.stringify({
    check: "wordpresshx-plugin-block-editor-v1",
    block: blockName,
    registered,
    persistedContent: persisted.content,
    reloaded,
    frontEndContainsSavedMarkup: true,
    outcome: "passed",
  })}\n`,
);
