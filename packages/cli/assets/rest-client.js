/**
 * @typedef {"string" | "integer" | "boolean" | { oneOf: (string | number)[] } | { list: Shape } | { record: [string, Shape][] }} Shape
 * @typedef {{ path: string, slashes?: string[], query?: string[], body?: string[], nullable?: boolean, answer: Shape }} Route
 */

/** A request that got no answer of the route's type. */
export class RestError extends Error {
  /**
   * @param {"wordpress" | "answer" | "network"} kind
   * @param {string} message
   * @param {{ status?: number, code?: string, data?: unknown, cause?: unknown }} details
   */
  constructor(kind, message, { status, code, data, cause } = {}) {
    super(message, cause === undefined ? undefined : { cause });
    this.name = "RestError";
    this.kind = kind;
    this.status = status;
    this.code = code;
    this.data = data;
  }
}

/** @param {{ url: string, headers?: RequestInit["headers"], fetch?: (url: string, init: RequestInit) => Promise<Response> }} options */
export function createClient({ url, headers, fetch: send }) {
  const root = restRoot(url);
  return {
    /**
     * @param {string} name
     * @param {Record<string, unknown>} [params]
     * @param {RequestInit} [init]
     */
    async request(name, params, init) {
      const route = Object.hasOwn(routes, name) ? routes[name] : undefined;
      if (route === undefined) {
        throw new TypeError(`${name} is not a route of this plugin`);
      }
      const method = name.slice(0, name.indexOf(" "));
      const rest = new Map(Object.entries(params ?? {}).filter(([, value]) => value !== undefined));
      const path = route.path.replace(/\{(\w+)\}/g, (_, key) => {
        const value = pathValue(name, key, rest.get(key), route.slashes?.includes(key) ?? false);
        rest.delete(key);
        return value;
      });
      const query = new URLSearchParams();
      for (const key of route.query ?? []) {
        const value = rest.get(key);
        rest.delete(key);
        if (value !== undefined && value !== null) {
          query.append(key, String(value));
        }
      }
      /** @type {[string, unknown][]} */
      const body = [];
      for (const key of route.body ?? []) {
        if (rest.has(key)) {
          body.push([key, rest.get(key)]);
          rest.delete(key);
        }
      }
      if (rest.size > 0) {
        throw new TypeError(`${name} has no value named ${[...rest.keys()].join(", ")}`);
      }
      const sent = new Headers(headers);
      new Headers(init?.headers).forEach((value, key) => sent.set(key, value));
      // fetch would carry the caller's headers, such as a nonce, to the address of a redirect, and repeat a POST as a GET.
      const follow = method === "GET" && [...sent.keys()].length === 0;
      sent.set("Accept", "application/json");
      if (route.body) {
        sent.set("Content-Type", "application/json");
      }
      // The REST root of a site with plain permalinks holds the path in its own query: /?rest_route=/
      let target = root + path;
      if (`${query}` !== "") {
        target += `${target.includes("?") ? "&" : "?"}${query}`;
      }
      let response;
      let text;
      try {
        response = await (send ?? fetch)(target, {
          ...init,
          method,
          redirect: follow ? "follow" : "manual",
          headers: sent,
          ...(route.body ? { body: JSON.stringify(Object.fromEntries(body)) } : {}),
        });
        text = await response.text();
      } catch (cause) {
        if (init?.signal?.aborted) {
          throw cause;
        }
        throw new RestError("network", `${name}: the request failed before a whole answer came`, { cause });
      }
      const { status } = response;
      // A browser hides the status of a redirect that it does not follow.
      if (response.type === "opaqueredirect" || [301, 302, 303, 307, 308].includes(status)) {
        const message = `${name}: the site redirected the request, and the client does not follow; url must be the address that the site redirects to`;
        throw new RestError("answer", message, status === 0 ? {} : { status });
      }
      let value;
      try {
        value = JSON.parse(text);
      } catch (cause) {
        const problem =
          text === "" ? `the answer with status ${status} is empty` : status >= 500 ? `the site answered with status ${status} and no JSON` : `the answer with status ${status} is not JSON; is the client's url the site's REST root?`;
        throw new RestError("answer", `${name}: ${problem}`, { status, cause });
      }
      if (!response.ok) {
        if (!isRecord(value) || typeof value.code !== "string" || typeof value.message !== "string") {
          throw new RestError("answer", `${name}: the answer with status ${status} is not a WordPress error`, { status });
        }
        if (route.nullable && status === 404 && value.code === "wordpresshx_not_found") {
          return null;
        }
        throw new RestError("wordpress", value.message, { status, code: value.code, data: value.data });
      }
      return decode(route.answer, value, "answer", (problem) => new RestError("answer", `${name}: ${problem}`, { status }));
    },
  };
}

/**
 * The REST root without its last slash. An error does not repeat the url, which may hold a password.
 * @param {string} url
 */
function restRoot(url) {
  let parsed;
  try {
    parsed = new URL(url);
  } catch {
    // The error of URL holds the url.
  }
  if (parsed === undefined || !/^https?:$/.test(parsed.protocol)) {
    throw new TypeError("createClient: url must be an absolute http or https address, such as https://example.org/wp-json/");
  }
  if (parsed.username !== "" || parsed.password !== "") {
    throw new TypeError("createClient: url must not hold a user name or a password; pass them in headers");
  }
  if (!/^[^?#]*(\?rest_route=\/*)?$/.test(url)) {
    throw new TypeError("createClient: url must have no fragment, and no query but ?rest_route=/");
  }
  return url.replace(/\/+$/, "");
}

/**
 * One path value as text. A value that would name another path, such as "..", never reaches the site.
 * @param {string} name
 * @param {string} key
 * @param {unknown} value
 * @param {boolean} slashes
 */
function pathValue(name, key, value, slashes) {
  const text = value === undefined || value === null ? "" : String(value);
  const segments = slashes ? text.split("/") : [text];
  if (segments.some((segment) => segment === "" || segment === "." || segment === ".." || segment.includes("/"))) {
    throw new TypeError(`${name}: ${key} is missing or cannot be part of a path`);
  }
  // Apache answers a path with %2F with a 404 of its own.
  return segments.map(encodeURIComponent).join("/");
}

/**
 * @param {unknown} value
 * @returns {value is Record<string, unknown>}
 */
function isRecord(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * The value with exactly the declared fields, or an error that names the first place that differs.
 * @param {Shape} shape
 * @param {unknown} value
 * @param {string} at
 * @param {(problem: string) => RestError} refuse
 * @returns {unknown}
 */
function decode(shape, value, at, refuse) {
  if (typeof shape === "string") {
    if (shape === "integer" ? !Number.isInteger(value) : typeof value !== shape) {
      throw refuse(`${at} is not ${shape === "integer" ? "an" : "a"} ${shape}`);
    }
    return value;
  }
  if ("oneOf" in shape) {
    if (!shape.oneOf.some((constant) => constant === value)) {
      throw refuse(`${at} is not one of ${JSON.stringify(shape.oneOf)}`);
    }
    return value;
  }
  if ("list" in shape) {
    if (!Array.isArray(value)) {
      throw refuse(`${at} is not an array`);
    }
    return value.map((item, index) => decode(shape.list, item, `${at}[${index}]`, refuse));
  }
  if (!isRecord(value)) {
    throw refuse(`${at} is not an object`);
  }
  return Object.fromEntries(shape.record.map(([key, field]) => [key, decode(field, value[key], `${at}.${key}`, refuse)]));
}
