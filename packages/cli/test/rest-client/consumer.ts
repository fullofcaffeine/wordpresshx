// A site's code, written by hand and compiled with `tsc --strict`. A line below `@ts-expect-error` must not compile:
// tsc reports the comment itself when the line does.
import { type Answer, createClient, type Params, RestError } from "workshop-desk-client";

const desk = createClient({ url: "https://example.org/wp-json/" });
export const editor = createClient({ url: "https://example.org/wp-json/", headers: { Authorization: "Basic eDp5" } });
export const visitor = createClient({ url: "https://example.org/wp-json/", headers: new Headers([["X-Trace", "1"]]) });
// @ts-expect-error A header is a text; a type that this project does not have would be `any` with skipLibCheck.
export const wrong = createClient({ url: "https://example.org/wp-json/", headers: 7 });

export async function freePlaces(id: number): Promise<number> {
  const sessions = await desk.request("GET /workshops/{id}/sessions", { id, from: "2027-03-01", level: "advanced" });
  return sessions.reduce((sum, session) => sum + session.free, 0);
}

export async function book(id: number, name: string): Promise<string> {
  try {
    const booking = await desk.request("POST /workshops/{id}/bookings", { id, name, places: 2 }, { signal: AbortSignal.timeout(5000) });
    return `${booking.name}: ${booking.places}, ${booking.note}`;
  } catch (error) {
    if (error instanceof RestError && error.kind === "wordpress" && error.status === 401) {
      return `Please log in (${error.code})`;
    }
    throw error;
  }
}

export async function title(id: number): Promise<string> {
  const workshop = await desk.request("GET /workshops/{id}", { id });
  // @ts-expect-error The workshop may be missing.
  workshop.title;
  return workshop?.title ?? "No such workshop";
}

type Workshop = NonNullable<Answer<"GET /workshops/{id}">>;
export const levels: Record<Workshop["level"], string> = { beginner: "First steps", advanced: "For the experienced" };
export const booking: Params<"POST /workshops/{id}/bookings"> = { id: 7, name: "Ada", places: 1, note: null };
export const bySlug: Promise<Workshop | null> = desk.request("GET /workshops/{slug}", { slug: "fish-and-chips" });

export async function mistakes(): Promise<void> {
  // @ts-expect-error A path value of another type.
  await desk.request("GET /workshops/{id}", { id: "7" });
  // @ts-expect-error The path value is missing.
  await desk.request("GET /workshops/{id}");
  // @ts-expect-error A required query value is missing.
  await desk.request("GET /workshops/{id}/sessions", { id: 7 });
  // @ts-expect-error A required body field is missing.
  await desk.request("POST /workshops/{id}/bookings", { id: 7, name: "Ada" });
  // @ts-expect-error A body field that the route does not take.
  await desk.request("POST /workshops/{id}/bookings", { id: 7, name: "Ada", places: 1, colour: "red" });
  // @ts-expect-error Not one of the levels.
  await desk.request("GET /workshops/{id}/sessions", { id: 7, from: "2027-03-01", level: "expert" });
  // @ts-expect-error No such route.
  await desk.request("GET /workshop/{id}", { id: 7 });
  // @ts-expect-error No such route with this method.
  await desk.request("DELETE /workshops/{id}", { id: 7 });
  // @ts-expect-error No such field in the answer.
  (await desk.request("GET /workshops/{id}", { id: 7 }))?.name;
}
