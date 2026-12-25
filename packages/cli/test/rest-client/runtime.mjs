// What the generated client sends and what it makes of an answer. Every answer below is written by hand, after WordPress
// 7.0's own. Usage: node runtime.mjs <client folder>
import assert from "node:assert/strict";
import { createServer } from "node:http";
import test from "node:test";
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

test("path and query values are encoded, and one left out is not sent", async () => {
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
});

test("a write sends its body as JSON, without the path value", async () => {
  const { client, requests } = site(200, BOOKING, { headers: { Authorization: "Basic eDp5" } });
  assert.deepEqual(await client.request(BOOK, { id: 7, name: "Ada", places: 2, note: null }, { headers: { "X-Trace": "1" } }), BOOKING);
  assert.deepEqual(requests, [
    {
      url: "https://example.org/wp-json/workshop-desk/v1/workshops/7/bookings",
      method: "POST",
      headers: { accept: "application/json", authorization: "Basic eDp5", "content-type": "application/json", "x-trace": "1" },
      body: '{"name":"Ada","places":2,"note":null}',
      redirect: "manual",
      cache: undefined,
    },
  ]);
});

test("url is the REST root: with plain permalinks it holds the path in its own query", async () => {
  for (const [url, sent] of [
    ["https://example.org/?rest_route=/", "https://example.org/?rest_route=/workshop-desk/v1/workshops/7/sessions&from=a"],
    ["http://localhost:8080/index.php?rest_route=/", "http://localhost:8080/index.php?rest_route=/workshop-desk/v1/workshops/7/sessions&from=a"],
    ["https://example.org/wp-json", "https://example.org/wp-json/workshop-desk/v1/workshops/7/sessions?from=a"],
  ]) {
    const { client, requests } = site(200, [], { url });
    await client.request(SESSIONS, { id: 7, from: "a" });
    assert.equal(requests[0].url, sent);
  }
});

test("createClient refuses a url that is no REST root, without repeating it", () => {
  const absolute = "createClient: url must be an absolute http or https address, such as https://example.org/wp-json/";
  const login = "createClient: url must not hold a user name or a password; pass them in headers";
  const query = "createClient: url must have no fragment, and no query but ?rest_route=/";
  for (const [url, message] of [
    ["/wp-json/", absolute],
    ["", absolute],
    ["ftp://example.org/", absolute],
    ["https://ada:secret@example.org/wp-json/", login],
    ["https://ada@example.org/wp-json/", login],
    ["https://ada:secret@example.org:port/", absolute],
    ["https://example.org/wp-json/?lang=de", query],
    ["https://example.org/wp-json/?", query],
    ["https://example.org/?rest_route=/&lang=de", query],
    ["https://example.org/wp-json/#top", query],
  ]) {
    assert.throws(
      () => createClient({ url }),
      (error) => error instanceof TypeError && error.message === message && !JSON.stringify({ ...error, cause: String(error.cause) }).includes("secret"),
      url,
    );
  }
});

test("a path value keeps its slashes where the route's own pattern may match one, and never leads to another path", async () => {
  const answer = JSON.parse('{"path":"a/b c","__proto__":"plain"}');
  const { client, requests } = site(200, answer);
  assert.deepEqual(await client.request(FILE, { path: "a/b c?" }), answer);
  // Apache answers a path with %2F with a 404 of its own.
  assert.equal(requests[0].url, "https://example.org/wp-json/workshop-desk/v1/v1.0/files/a/b%20c%3F");
  for (const path of ["", ".", "..", "a/../b", "/a", undefined, null]) {
    await assert.rejects(client.request(FILE, { path }), TypeError, String(path));
  }
  await assert.rejects(client.request(FIND, { id: "7/sessions" }), TypeError);
  await assert.rejects(client.request("GET /workshops/{slug}", { slug: "fish/sessions" }), TypeError);
  assert.equal(requests.length, 1);
});

test("a name that the route does not have is refused before anything is sent, by its name only", async () => {
  const { client, requests } = site(200, BOOKING);
  await assert.rejects(client.request(FIND, { id: 7, colour: "red" }), new TypeError("GET /workshops/{id} has no value named colour"));
  await assert.rejects(
    client.request(BOOK, { id: 7, name: "Ada", places: 2, password: "secret" }),
    new TypeError("POST /workshops/{id}/bookings has no value named password"),
  );
  await assert.rejects(client.request("GET /nothing"), TypeError);
  await assert.rejects(client.request("constructor"), TypeError);
  assert.equal(requests.length, 0);
});

test("the answer has exactly the declared fields, and its texts are as sent; the route's own 404 is null", async () => {
  assert.deepEqual(await site(200, { ...WORKSHOP, extra: 1 }).client.request(FIND, { id: 7 }), WORKSHOP);
  assert.equal(await site(404, { code: "wordpresshx_not_found", message: "Not found.", data: { status: 404 } }).client.request(FIND, { id: 8 }), null);
});

test("a field may have any name", async () => {
  const answer = await site(200, '{"path":"a","__proto__":"plain"}').client.request(FILE, { path: "a" });
  assert.deepEqual(Object.entries(answer), [["path", "a"], ["__proto__", "plain"]]);
  assert.equal(Object.getPrototypeOf(answer), Object.prototype);
  assert.equal((await failure(site(200, '{"path":"a"}').client.request(FILE, { path: "a" }))).message, `${FILE}: answer.__proto__ is not a string`);
});

/** Run `use` with a local site that redirects every request to a second one, and give the requests that the second got. */
async function redirected(status, use) {
  const reached = [];
  const other = createServer((request, response) => {
    reached.push(request.headers);
    response.end(JSON.stringify(WORKSHOP));
  });
  await new Promise((listening) => other.listen(0, "127.0.0.1", listening));
  const first = createServer((request, response) => {
    response.writeHead(status, { Location: `http://127.0.0.1:${other.address().port}${request.url}` });
    response.end();
  });
  await new Promise((listening) => first.listen(0, "127.0.0.1", listening));
  try {
    await use(`http://127.0.0.1:${first.address().port}/wp-json/`);
  } finally {
    for (const server of [first, other]) {
      server.closeAllConnections();
      server.close();
    }
  }
  return reached;
}

test("a request with headers of the caller's never follows a redirect, which would carry them to another site", async () => {
  const refused = (route) => ({
    kind: "answer",
    status: 301,
    code: undefined,
    message: `${route}: the site redirected the request, and the client does not follow; url must be the address that the site redirects to`,
    data: undefined,
  });
  const reached = await redirected(301, async (url) => {
    const user = createClient({ url, headers: { "X-WP-Nonce": "secret" } });
    assert.deepEqual(await failure(user.request(FIND, { id: 7 })), refused(FIND));
    assert.deepEqual(await failure(user.request(FIND, { id: 7 }, { redirect: "follow" })), refused(FIND));
    assert.deepEqual(await failure(createClient({ url }).request(FIND, { id: 7 }, { headers: { "X-Key": "secret" } })), refused(FIND));
    // fetch would repeat the POST as a GET without its body.
    assert.deepEqual(await failure(createClient({ url }).request(BOOK, { id: 7, name: "Ada", places: 2 })), refused(BOOK));
  });
  assert.deepEqual(reached, []);
});

test("a read without headers follows a redirect", async () => {
  const reached = await redirected(302, async (url) => {
    assert.deepEqual(await createClient({ url }).request(FIND, { id: 7 }), WORKSHOP);
  });
  assert.equal(reached.length, 1);
});

test("a browser hides the status of a redirect", async () => {
  const opaque = { type: "opaqueredirect", status: 0, ok: false, text: async () => "" };
  const { kind, status, message } = await failure(createClient({ url: "https://example.org/wp-json/", fetch: async () => opaque }).request(BOOK, { id: 7, name: "Ada", places: 2 }));
  assert.deepEqual([kind, status], ["answer", undefined]);
  assert.match(message, /the site redirected the request/);
});

test("WordPress errors: a refused visitor, and a 404 that is not the route's own (the plugin is off)", async () => {
  for (const [status, code, message] of [
    [401, "rest_forbidden", "Sorry, you are not allowed to do that."],
    [404, "rest_no_route", "No route was found matching the URL and request method."],
  ]) {
    const answer = site(status, { code, message, data: { status } });
    assert.deepEqual(await failure(answer.client.request(FIND, { id: 7 })), { kind: "wordpress", status, code, message, data: { status } });
  }
});

test("something else than WordPress answered, or WordPress printed text before its JSON", async () => {
  for (const [status, body, message] of [
    [200, "", "GET /workshops/{id}: the answer with status 200 is empty"],
    [502, "<html>Bad gateway</html>", "GET /workshops/{id}: the site answered with status 502 and no JSON"],
    [404, "<html>Not found</html>", "GET /workshops/{id}: the answer with status 404 is not JSON; is the client's url the site's REST root?"],
    [200, `Warning: x${JSON.stringify(WORKSHOP)}`, "GET /workshops/{id}: the answer with status 200 is not JSON; is the client's url the site's REST root?"],
    [500, { error: "x" }, "GET /workshops/{id}: the answer with status 500 is not a WordPress error"],
  ]) {
    assert.deepEqual(await failure(site(status, body).client.request(FIND, { id: 7 })), { kind: "answer", status, code: undefined, message, data: undefined });
  }
});

test("an answer of another type names the first place that differs, and not the value, which may be private", async () => {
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
});

test("no answer; and a request that the caller itself aborts keeps the caller's reason", async () => {
  const cause = new TypeError("fetch failed");
  const broken = createClient({ url: "https://example.org/wp-json", fetch: () => Promise.reject(cause) });
  await assert.rejects(broken.request(FIND, { id: 7 }), (error) => error instanceof RestError && error.kind === "network" && error.status === undefined && error.cause === cause);
  const reason = new Error("the page was left");
  const waiting = createClient({
    url: "https://example.org/wp-json",
    fetch: (_, init) => (init.signal.throwIfAborted(), assert.fail("sent")),
  });
  await assert.rejects(waiting.request(FIND, { id: 7 }, { signal: AbortSignal.abort(reason) }), reason);
});
