// The REST routes of workshop-desk 1.2.0. `wphx build` writes this file; change the routes in the plugin instead.

/** Each route by its method and path. A text is as the route sends it: a stored title may hold HTML. */
export interface Routes {
  /** Anyone may call it. */
  "GET /workshops/{id}/sessions": {
    params: {
      id: number;
      from: string;
      level?: "beginner" | "advanced" | undefined;
      /** Left out, it is 1. */
      page?: number | undefined;
      /** Left out, it is "any *\/ all". */
      room?: string | undefined;
    };
    answer: Array<{ day: string; free: number; stars: 1 | 2; host: { name: string } }>;
  };
  /** Only for a user with the capability `edit_posts`. */
  "POST /workshops/{id}/bookings": {
    params: {
      id: number;
      name: string;
      places: number;
      note?: string | null | undefined;
    };
    answer: { workshop: number; name: string; places: number; note: string };
  };
  /** Anyone may call it. */
  "GET /workshops/{id}": {
    params: {
      id: number;
    };
    answer: { id: number; title: string; level: "beginner" | "advanced"; online: boolean } | null;
  };
  /** Anyone may call it. */
  "GET /workshops/{slug}": {
    params: {
      slug: string;
    };
    answer: { id: number; title: string; level: "beginner" | "advanced"; online: boolean } | null;
  };
  /** Anyone may call it. */
  "GET /v1.0/files/{path}": {
    params: {
      path: string;
    };
    answer: { path: string; __proto__: string };
  };
}
