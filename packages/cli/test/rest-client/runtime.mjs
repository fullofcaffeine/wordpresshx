// What the generated client sends and what it makes of an answer. Every answer below is written by hand, after WordPress
// 7.0's own. Usage: node runtime.mjs <client folder>
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";

const { createClient, RestError } = await import(pathToFileURL(`${process.argv[2]}/index.js`).href);

/** A client whose site gives this one answer, and the requests that it got. */
function site(status, body, options = {}) {
  const requests = [];
  const client = createClient({
    url: "https://example.org/wp-json/",
    fetch: async (url, init) => {
      requests.push({ url, method: init.method, headers: Object.fromEntries(init.headers), body: init.body, redirect: init.redirect, cache: init.cache });
      return new Response(typeof body === "string" ? body : JSON.stringify(body), { status });
    },
    ...options,
  });
  return { client, requests };
}

const FIND = "GET /workshops/{id}";
const SESSIONS = "GET /workshops/{id}/sessions";
const BOOK = "POST /workshops/{id}/bookings";
const FILE = "GET /v1.0/files/{path}";
const WORKSHOP = { id: 7, title: "Fish &amp; Chips", level: "beginner", online: false };
const BOOKING = { workshop: 7, name: "Ada", places: 2, note: "none" };

// A path value and query values; a value left out is not sent, and a text is encoded.
{
  const answer = [{ day: "2027-03-01", free: 3, stars: 2, host: { name: "Ada" } }];
  const { client, requests } = site(200, answer);
  assert.deepEqual(await client.request(SESSIONS, { id: 7, from: "1 & 2=é", level: undefined, page: 2 }, { cache: "no-store" }), answer);
  assert.deepEqual(requests, [
    {
      url: "https://example.org/wp-json/workshop-desk/v1/workshops/7/sessions?from=1+%26+2%3D%C3%A9&page=2",
      method: "GET",
      headers: { accept: "application/json" },
      body: undefined,
      redirect: "follow",
      cache: "no-store",
    },
  ]);
}

// A write sends its body as JSON, without the path value, and never follows a redirect, which would drop the body.
{
  const { client, requests } = site(200, BOOKING, { headers: { Authorization: "Basic eDp5" } });
  assert.deepEqual(await client.request(BOOK, { id: 7, name: "Ada", places: 2, note: null }, { headers: { "X-Trace": "1" } }), BOOKING);
  assert.deepEqual(requests, [
    {
      url: "https://example.org/wp-json/workshop-desk/v1/workshops/7/bookings",
      method: "POST",
      headers: { accept: "application/json", authorization: "Basic eDp5", "content-type": "application/json", "x-trace": "1" },
      body: '{"name":"Ada","places":2,"note":null}',
      redirect: "error",
      cache: undefined,
    },
  ]);
}

// Plain permalinks: the REST root holds the path in its own query.
{
  const { client, requests } = site(200, [], { url: "https://example.org/?rest_route=/" });
  await client.request(SESSIONS, { id: 7, from: "a" });
  assert.equal(requests[0].url, "https://example.org/?rest_route=/workshop-desk/v1/workshops/7/sessions&from=a");
}

// Only a pattern of the route's own may match a slash; no value may lead to another path.
{
  const { client, requests } = site(200, { path: "a/b c" });
  assert.deepEqual(await client.request(FILE, { path: "a/b c" }), { path: "a/b c" });
  assert.equal(requests[0].url, "https://example.org/wp-json/workshop-desk/v1/v1.0/files/a%2Fb%20c");
  for (const path of ["", ".", "..", "a/../b", "/a", undefined, null]) {
    await assert.rejects(client.request(FILE, { path }), TypeError, String(path));
  }
  await assert.rejects(client.request(FIND, { id: "7/sessions" }), TypeError);
  await assert.rejects(client.request("GET /workshops/{id:[a-z-]+}", { id: "fish/sessions" }), TypeError);
  await assert.rejects(client.request(FIND, { id: 7, colour: "red" }), new TypeError("GET /workshops/{id} has no value named colour"));
  await assert.rejects(client.request("GET /nothing"), TypeError);
  await assert.rejects(client.request("constructor"), TypeError);
  assert.equal(requests.length, 1);
}

// The answer has exactly the declared fields, and its texts are as sent. The route's own 404 is null.
assert.deepEqual(await site(200, { ...WORKSHOP, extra: 1 }).client.request(FIND, { id: 7 }), WORKSHOP);
assert.equal(await site(404, { code: "wordpresshx_not_found", message: "Not found.", data: { status: 404 } }).client.request(FIND, { id: 8 }), null);

/** The error of a request, as its fields. */
async function failure(promise) {
  const error = await promise.then(
    () => assert.fail("the request did not fail"),
    (reason) => reason,
  );
  assert.ok(error instanceof RestError && error instanceof Error, String(error));
  const { name, kind, status, code, message, data } = error;
  assert.equal(name, "RestError");
  return { kind, status, code, message, data };
}

// WordPress errors: a refused visitor, and a 404 that is not the route's own (the plugin is off).
for (const [status, code, message] of [
  [401, "rest_forbidden", "Sorry, you are not allowed to do that."],
  [404, "rest_no_route", "No route was found matching the URL and request method."],
]) {
  const answer = site(status, { code, message, data: { status } });
  assert.deepEqual(await failure(answer.client.request(FIND, { id: 7 })), { kind: "wordpress", status, code, message, data: { status } });
}

// Something else than WordPress answered, or WordPress printed text before its JSON.
for (const [status, body, message] of [
  [502, "<html>Bad gateway</html>", "GET /workshops/{id}: the answer with status 502 is not JSON; is the client's url the site's REST root?"],
  [200, `Warning: x${JSON.stringify(WORKSHOP)}`, "GET /workshops/{id}: the answer with status 200 is not JSON; is the client's url the site's REST root?"],
  [500, { error: "x" }, "GET /workshops/{id}: the answer with status 500 is not a WordPress error"],
]) {
  assert.deepEqual(await failure(site(status, body).client.request(FIND, { id: 7 })), { kind: "answer", status, code: undefined, message, data: undefined });
}

// An answer of another type names the first place that differs, and not the value, which may be private.
const SESSION = { day: "2027-03-01", free: 3, stars: 2, host: { name: "Ada" } };
for (const [route, params, body, problem] of [
  [FIND, { id: 7 }, { ...WORKSHOP, id: "7" }, "answer.id is not an integer"],
  [FIND, { id: 7 }, { ...WORKSHOP, id: 7.5 }, "answer.id is not an integer"],
  [FIND, { id: 7 }, { ...WORKSHOP, title: null }, "answer.title is not a string"],
  [FIND, { id: 7 }, { ...WORKSHOP, online: 0 }, "answer.online is not a boolean"],
  [FIND, { id: 7 }, { ...WORKSHOP, level: "expert" }, 'answer.level is not one of ["beginner","advanced"]'],
  [FIND, { id: 7 }, null, "answer is not an object"],
  [FIND, { id: 7 }, [], "answer is not an object"],
  [SESSIONS, { id: 7, from: "a" }, {}, "answer is not an array"],
  [SESSIONS, { id: 7, from: "a" }, [SESSION, { ...SESSION, stars: "2" }], "answer[1].stars is not one of [1,2]"],
  [SESSIONS, { id: 7, from: "a" }, [{ ...SESSION, host: {} }], "answer[0].host.name is not a string"],
]) {
  assert.deepEqual(await failure(site(200, body).client.request(route, params)), {
    kind: "answer",
    status: 200,
    code: undefined,
    message: `${route}: ${problem}`,
    data: undefined,
  });
}

// No answer; and a request that the caller itself aborts keeps the caller's reason.
{
  const cause = new TypeError("fetch failed");
  const broken = createClient({ url: "https://example.org/wp-json", fetch: () => Promise.reject(cause) });
  await assert.rejects(broken.request(FIND, { id: 7 }), (error) => error instanceof RestError && error.kind === "network" && error.status === undefined && error.cause === cause);
  const reason = new Error("the page was left");
  const waiting = createClient({
    url: "https://example.org/wp-json",
    fetch: (_, init) => (init.signal.throwIfAborted(), assert.fail("sent")),
  });
  await assert.rejects(waiting.request(FIND, { id: 7 }, { signal: AbortSignal.abort(reason) }), reason);
}
