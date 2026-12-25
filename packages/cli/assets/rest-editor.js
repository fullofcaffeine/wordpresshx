
// The end of `rest-client.js` in an editor or view script (PluginRestClient.editorModule): createClient above, with
// WordPress's own apiFetch, which knows the REST root and the user's nonce, and renews a nonce that has expired.
import apiFetch from "@wordpress/api-fetch";

/** createClient needs a REST root. apiFetch puts the site's own in its place. */
const ROOT = "https://wordpress.invalid";

/** The errors that apiFetch makes itself, whose messages are in the user's language. */
const KINDS = new Map([
  ["offline_error", "network"],
  ["fetch_error", "network"],
  ["invalid_json", "answer"],
]);

/** apiFetch as createClient's fetch. It renews a nonce only when it reads the answer itself, so the answer is written again here. */
async function send(target, { method, body, signal }) {
  let answer;
  let status = 200;
  try {
    answer = await apiFetch({
      path: target.slice(ROOT.length),
      method,
      signal,
      ...(body === undefined ? {} : { body, headers: { "Content-Type": "application/json" } }),
    });
  } catch (error) {
    if (error instanceof Error) {
      throw error;
    }
    const kind = KINDS.get(error?.code);
    if (kind !== undefined) {
      throw new RestError(kind, error.message);
    }
    answer = error;
    status = error?.data?.status;
    if (!(status >= 400 && status <= 599)) {
      status = 500;
    }
  }
  return new Response(JSON.stringify(answer), { status });
}

/** Like createClient's request, but every failure is a RestError. */
export async function request(name, params, signal) {
  try {
    return await createClient({ url: ROOT, fetch: send }).request(name, params, { signal });
  } catch (error) {
    if (error.cause instanceof RestError) {
      throw error.cause;
    }
    throw error instanceof RestError ? error : new RestError("value", error.message, { cause: error });
  }
}
