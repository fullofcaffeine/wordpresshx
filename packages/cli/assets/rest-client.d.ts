/** What a route takes: its path values, its query values and the fields of its JSON body, in one object. */
export type Params<R extends keyof Routes> = Routes[R]["params"];

/** What a route answers. */
export type Answer<R extends keyof Routes> = Routes[R]["answer"];

export interface ClientOptions {
  /**
   * The site's REST root: `https://example.org/wp-json/`, or `https://example.org/?rest_route=/` with plain permalinks.
   * `createClient` throws a `TypeError` for a relative address, a login, a fragment or another query.
   */
  url: string;

  /**
   * Sent with every request. In wp-admin: `{"X-WP-Nonce": nonce}`, with the nonce of `wp_create_nonce("wp_rest")`.
   * On a server: `{Authorization: "Basic ..."}` with an application password, which must never reach a browser.
   */
  headers?: RequestInit["headers"];

  /** Used in place of the global `fetch`. */
  fetch?: (url: string, init: RequestInit) => Promise<Response>;
}

/** Options of one request, such as `signal`, `cache`, or `next` in Next.js. The client decides about redirects itself. */
export type RequestOptions = Omit<RequestInit, "method" | "body" | "redirect">;

export interface Client {
  /**
   * Calls one route and checks its answer. Rejects with a `RestError`; with the abort reason when `signal` aborts the
   * request; and with a `TypeError`, before anything is sent, for a path value that is empty, `.`, `..` or, unless the
   * route's own pattern may match one, holds a slash, and for a name that the route does not have. Only a read without
   * `headers` follows a redirect.
   */
  request<R extends keyof Routes>(
    route: R,
    ...rest: {} extends Params<R> ? [params?: Params<R>, options?: RequestOptions] : [params: Params<R>, options?: RequestOptions]
  ): Promise<Answer<R>>;
}

export function createClient(options: ClientOptions): Client;

/** A request that got no answer of the route's type. */
export class RestError extends Error {
  /**
   * - `wordpress`: WordPress or the plugin refused the request; `code`, `status` and `message` are its own.
   * - `answer`: something answered, but not with the route's type, such as a redirect.
   * - `network`: no whole answer came. A write may still have run on the site.
   */
  readonly kind: "wordpress" | "answer" | "network";

  /** The HTTP status; undefined for `network`, and for a redirect in a browser. */
  readonly status: number | undefined;

  /** WordPress's error code, such as `rest_forbidden`; undefined unless `kind` is `wordpress`. */
  readonly code: string | undefined;

  /** The `data` of a WordPress error, unchecked. */
  readonly data: unknown;
}
