// Call a plugin's REST routes in the test site through the clients that `wphx build` wrote.
// Usage: node first-vertical-client.mjs recipe-cards|workshop-desk <client folder> <REST root>
// WORDPRESSHX_TEST_HEADERS holds the headers of a logged-in user as JSON. Every expected value is written by hand.
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";

const [plugin, folder, url] = process.argv.slice(2);
const { createClient } = await import(pathToFileURL(`${folder}/index.js`).href);
const visitor = createClient({ url });
const user = createClient({ url, headers: JSON.parse(process.env.WORDPRESSHX_TEST_HEADERS) });
const refused = { name: "RestError", kind: "wordpress", status: 401, code: "rest_forbidden", message: "Sorry, you are not allowed to do that." };

if (plugin === "recipe-cards") {
  assert.deepEqual(await visitor.request("GET /convert/{grams}", { grams: 250 }), { grams: 250, ounces: 9 });
  await assert.rejects(visitor.request("GET /convert/{grams}", { grams: 2147483648 }), { kind: "wordpress", status: 400, code: "rest_invalid_param" });
  // Two of the recipes that first-vertical-wordpress.php stores have this course. A name is as WordPress stores it.
  const recipes = await visitor.request("GET /recipes", { course: "breakfast-brunch" });
  assert.deepEqual(recipes.map(({ dish, minutes, servings, vegetarian }) => ({ dish, minutes, servings, vegetarian })), [
    { dish: 'Lemon <em>pancakes</em> & "syrup"', minutes: 35, servings: 4, vegetarian: true },
    { dish: "Waffles for two", minutes: 25, servings: 2, vegetarian: false },
  ]);
  assert.ok((await visitor.request("GET /recipes")).length > recipes.length);
  assert.deepEqual(await visitor.request("GET /recipes/{id}", { id: recipes[1].id }), recipes[1]);
  assert.equal(await user.request("GET /recipes/{id}", { id: 99999999 }), null);
  // A correction, and back. The waffles take 25 minutes and serve 2, and a field that is left out stays.
  const waffles = recipes[1];
  await assert.rejects(visitor.request("PATCH /recipes/{id}", { id: waffles.id, minutes: 5 }), refused);
  assert.deepEqual(await user.request("PATCH /recipes/{id}", { id: waffles.id, minutes: 30 }), { ...waffles, minutes: 30 });
  assert.deepEqual(await user.request("PATCH /recipes/{id}", { id: waffles.id, minutes: 25 }), waffles);
  assert.equal(await user.request("PATCH /recipes/{id}", { id: 99999999, minutes: 5 }), null);
} else {
  const booking = { id: 7, name: "Zoë & Ada", places: 2 };
  await assert.rejects(visitor.request("POST /workshops/{id}/bookings", booking), refused);
  assert.deepEqual(await user.request("POST /workshops/{id}/bookings", booking), { workshop: 7, name: "Zoë & Ada", places: 2, note: "none" });
  await assert.rejects(user.request("POST /workshops/{id}/bookings", { ...booking, places: "2" }), { kind: "wordpress", status: 400, code: "rest_invalid_param" });
  const day = "50% + 1 & 2=3/é";
  assert.deepEqual(await visitor.request("GET /workshops/{id}/sessions", { id: 7, from: day, level: "advanced" }), [
    { day, free: 1, stars: 2, host: { name: "Ada" } },
  ]);
  assert.equal((await visitor.request("GET /workshops/{slug}", { slug: "fish-and-chips" }))?.id, 7);
  assert.equal(await visitor.request("GET /workshops/{id}", { id: 8 }), null);
  const file = await visitor.request("GET /v1.0/files/{path}", { path: "a b/50%/é+.txt" });
  assert.deepEqual(file, JSON.parse('{"path":"a b/50%/é+.txt","__proto__":"plain"}'));
}
