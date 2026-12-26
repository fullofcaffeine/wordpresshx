import assert from "node:assert/strict";
import fs from "node:fs";
import process from "node:process";

import { chromium } from "playwright";

// Uses the block of packages/cli/test/rest-calls in the WordPress 7.0 block
// editor: what Rest.use shows while a request runs and after it, and what
// Rest.call gives. Every expected text is written by hand from the block's
// source and from prepare in editor-examples-wordpress.php. Arguments: the
// site, two posts, and the evidence file.
const [baseUrl, postId, otherId, evidencePath] = process.argv.slice(2);
assert.match(baseUrl, /^http:\/\/[a-z0-9-]+$/);
assert.match(postId, /^[1-9][0-9]*$/);
assert.match(otherId, /^[1-9][0-9]*$/);
assert.ok(evidencePath);
const TITLE = "Typed release note";
const OTHER_TITLE = "Übersetzte Notiz";

const browser = await chromium.launch({ headless: true });
const page = await (await browser.newContext({ viewport: { width: 1440, height: 1000 } })).newPage();
page.setDefaultTimeout(30_000);
const errors = [];
page.on("pageerror", (error) => errors.push(error.message));

await page.goto(`${baseUrl}/wp-login.php`, { waitUntil: "domcontentloaded" });
// WordPress moves the focus to the name 200 ms after the page has loaded: before that, the password could go into the name's field.
await page.locator("#user_login:focus").waitFor();
await page.locator("#user_login").fill("wordpresshx_admin");
await page.locator("#user_pass").fill("wordpresshx-test-only");
await Promise.all([page.waitForURL(/\/wp-admin\//, { waitUntil: "commit" }), page.locator("#wp-submit").click()]);

// The requests to the plugin's routes, as "<method> <path>". `answer` replaces the site's own answer to the next ones.
const sent = [];
let answer = (route) => route.continue();
await page.route(
  (url) => decodeURIComponent(url.href).includes("/recipe-desk/v1/"),
  (route) => {
    const request = route.request();
    sent.push(`${request.method()} ${decodeURIComponent(request.url()).split("/recipe-desk/v1")[1]}`);
    return answer(route);
  }
);

await page.goto(`${baseUrl}/wp-admin/post.php?post=${postId}&action=edit`, { waitUntil: "domcontentloaded" });
await page.waitForFunction(() => window.wp?.data?.select("core/editor")?.getCurrentPostId() && window.wp.blocks.getBlockType("recipe-desk/recipe-link"));
await page.evaluate((id) => {
  window.wp.data.dispatch("core/preferences").set("core/edit-post", "welcomeGuide", false);
  window.wp.data.dispatch("core/block-editor").insertBlock(window.wp.blocks.createBlock("recipe-desk/recipe-link", { id }), 0);
}, Number(postId));

const canvas = page.frameLocator('iframe[name="editor-canvas"]');
const post = canvas.getByLabel("Post", { exact: true });
const title = canvas.getByLabel("Title", { exact: true });
const press = (name) => canvas.getByRole("button", { name, exact: true }).click();
const shows = (text) => canvas.locator("p.recipe").getByText(text, { exact: true }).waitFor();
const outcome = (text) => canvas.locator("p.outcome").getByText(text, { exact: true }).waitFor();

// The result, by one request, also after more renders.
await shows(`${postId}: ${TITLE}`);
await title.fill("Renamed");
await title.fill("");
assert.equal(sent.length, 1, sent.join("\n"));
assert.match(sent[0], new RegExp(`^GET /recipes/${postId}[?&]_locale=user$`));

// No value yet: nothing is sent, also not by the reading whose values are null from the start.
const other = (text) => canvas.locator("p.other").getByText(text, { exact: true }).waitFor();
await other("loading");
await post.fill("0");
await shows("Loading");
assert.equal(sent.length, 1, sent.join("\n"));

// The values as a record in state.
await post.fill(postId);
await shows(`${postId}: ${TITLE}`);
await press("Ask again");
await other(TITLE);
assert.match(sent.at(-1), new RegExp(`^GET /recipes/${postId}[?&]lang=de&_locale=user$`));

// The route's own 404.
await post.fill("999999");
await shows("No such recipe");

// The first answer comes after the second: "Loading" and never the last value's result, then the second's result only.
let release;
const held = new Promise((resolve) => (release = resolve));
let late;
answer = (route) => {
  answer = (next) => next.continue();
  // The view gives this request up, so the browser may refuse the answer.
  late = held.then(() => route.fulfill({ json: { id: 1, title: "Late", detail: "short" } })).catch(() => {});
};
await post.fill(postId);
await shows("Loading");
await post.fill(otherId);
await shows(`${otherId}: ${OTHER_TITLE}`);
release();
await late;
await title.fill("Another render");
assert.equal(await canvas.locator("p.recipe").textContent(), `${otherId}: ${OTHER_TITLE}`);

// Back to the last value before the answer of the one between: its old answer does not show, because the site is asked again.
const releases = [];
answer = (route) => new Promise((resolve) => releases.push(resolve)).then(() => route.continue()).catch(() => {});
const asked = async (id) => {
  const request = page.waitForRequest((candidate) => decodeURIComponent(candidate.url()).includes(`/recipe-desk/v1/recipes/${id}`));
  await post.fill(id);
  await request;
};
await asked(postId);
await asked(otherId);
assert.equal(await canvas.locator("p.recipe").textContent(), "Loading");
answer = (route) => route.continue();
for (const resolve of releases) {
  resolve();
}
await shows(`${otherId}: ${OTHER_TITLE}`);

// Failures: an answer of another type, one that is no JSON, and none.
for (const [replace, text] of [
  [(route) => route.fulfill({ json: { id: "7", title: "x", detail: "short" } }), "Failed: GET /recipes/{id}: answer.id is not an integer"],
  [(route) => route.fulfill({ status: 502, contentType: "text/html", body: "<p>Bad gateway</p>" }), "Failed: The response is not a valid JSON response."],
  [(route) => route.abort(), "Failed: Could not get a valid response from the server."],
]) {
  answer = replace;
  await post.fill("5");
  await shows(text);
  answer = (route) => route.continue();
  await post.fill("999999");
  await shows("No such recipe");
}

// WordPress refuses an expired nonce; apiFetch gets a new one and asks again.
await page.evaluate(() => (window.wp.apiFetch.nonceMiddleware.nonce = "expired"));
await post.fill(postId);
await shows(`${postId}: ${TITLE}`);

// A write, which the next read shows.
await title.fill("Renamed");
await press("Rename");
await outcome("Saved Renamed");
assert.match(sent.at(-1), new RegExp(`^POST /recipes/${postId}[?&]_locale=user$`));
await post.fill(otherId);
await shows(`${otherId}: ${OTHER_TITLE}`);
await post.fill(postId);
await shows(`${postId}: Renamed`);

// WordPress's own refusal; and a value that would lead to another path, for which nothing is sent.
await press("Open the safe");
await outcome("wordpress 403 rest_forbidden");
await title.fill("..");
const before = sent.length;
await press("Read the note");
await outcome("value: GET /notes/{name}: name is missing or cannot be part of a path");
assert.equal(sent.length, before);

assert.deepEqual(errors, []);
await browser.close();
fs.writeFileSync(evidencePath, `${JSON.stringify({ outcome: "passed", requests: sent.length })}\n`);
