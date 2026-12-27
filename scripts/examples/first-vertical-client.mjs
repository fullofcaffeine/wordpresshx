// Call a plugin's REST routes in the test site through the clients that `wphx build` wrote.
// Usage: node first-vertical-client.mjs recipe-cards|workshop-desk <client folder> <REST root>
// WORDPRESSHX_TEST_HEADERS holds the headers of each logged-in user as JSON. Every expected value is written by hand.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";

const [plugin, folder, url] = process.argv.slice(2);
const { createClient } = await import(pathToFileURL(`${folder}/index.js`).href);
const visitor = createClient({ url });
const headers = JSON.parse(process.env.WORDPRESSHX_TEST_HEADERS);
const user = createClient({ url, headers: headers.admin });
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
  // check_cases of test-first-vertical.py sends the same cases without the client, and expects the same answers of PHP.
  const users = { visitor, admin: user, subscriber: createClient({ url, headers: headers.subscriber }) };
  for (const { case: name, as, route, values, status, answer, code } of JSON.parse(readFileSync(new URL("workshop-desk-rest-cases.json", import.meta.url), "utf8"))) {
    const result = users[as].request(route, values);
    if (status === 200) assert.deepEqual(await result, answer, name);
    // The client gives the null of a route that may answer null, which PHP sends as this 404.
    else if (code === "wordpresshx_not_found") assert.equal(await result, null, name);
    else await assert.rejects(result, { name: "RestError", kind: "wordpress", status, code }, name);
  }
  assert.equal((await visitor.request("GET /workshops/{slug}", { slug: "fish-and-chips" }))?.id, 7);
  const file = await visitor.request("GET /v1.0/files/{path}", { path: "a b/50%/é+.txt" });
  assert.deepEqual(file, JSON.parse('{"path":"a b/50%/é+.txt","__proto__":"plain"}'));
}
