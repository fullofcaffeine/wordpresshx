# Limits

## What the compiler does not check

- Whether a permission is the right one, and whether the user may touch what an `Int` ID stands for. `Public` compiles on any route.
- What an `extern` takes and returns, null included, and the SQL that you send through one.
- The HTML in a post's rendered content.
- Your rules in general, and how the plugin looks and works. Only `wphx dev` shows that.

**Name each escape hatch in your report or pull request, with its reason**: every new `Public` route, `extern`, `WithoutPermissionCheck` call, `@:nullSafety(Off)` and declared hook.

## What WordPressHx cannot do yet

If a task needs one of these, stop and say so. Do not invent an API or write PHP into `build/`. An extern may be a way; propose it first.

- Write options, users, terms or comments, or read users and comments.
- Scheduled events (cron), WP-CLI commands, roles, e-mail, HTTP requests, file uploads, SQL or custom tables.
- Hooks whose filtered value is an array or an object. Firing a hook of WordPress or of another plugin.
- A REST answer with a status of your choice, a `Float`, or a null field.
- Settings other than a text or a checkbox. `<select>` and `<textarea>` in an admin form. Admin pages outside Tools.
- Meta on WordPress's own posts and pages. Lists sorted or compared by meta, except equality of one field.
- Rich text, media and select controls in the editor. npm packages with CSS, images or `import()`.
- The Interactivity API, block themes, `theme.json`, and a typed browser client for your routes.
