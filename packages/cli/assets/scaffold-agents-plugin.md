# Working on {{NAME}}

This WordPress plugin is written in Haxe with WordPressHx. `wphx` ({{VERSION}}, WordPress profile `{{PROFILE}}`) checks the Haxe and generates the PHP, the JavaScript, `block.json` and the plugin ZIP. Edit only the Haxe: a build replaces everything in `build/` and `dist/`. `wphx new plugin {{SLUG}}` wrote this file for coding agents. It is yours: no command changes it.

## The loop

1. Read the guide page for what you will change (see "The guide" below).
2. Change the Haxe in `src/`.
3. Run `wphx check --json` after each small change. It writes no files. Repair the first error, then run it again.
4. Run `wphx test` when you changed plain logic. It runs `test/**/*Test.hx` without WordPress.
5. Run `wphx build` when the task is done. It writes `dist/{{SLUG}}.zip`.
6. Run `wphx dev` to try the plugin in a local WordPress. It needs Docker, prints the address and the admin password, and rebuilds on each save until you stop it, so start it in the background.
7. A JavaScript error in the browser names a place in the minified script. Save the error with its stack in a file and run `wphx trace <file>`: it shows the Haxe line.

`wphx check --json` prints one JSON object per line. An error has `"event": "diagnostic"`; its `payload.diagnostic` has these fields:

```json
{
  "code": "WPHX7202",
  "source": {"path": "src/{{PATH}}/Site.hx", "origin": "project", "line": 23, "column": 4, "endLine": 23, "endColumn": 34},
  "problem": "`Rest.get` route `GET {{SLUG}}/v1/tasks` declares no permission.",
  "remediations": ["Pass `Public` or `UserCan` as the second argument, such as `Rest.get(\"/tasks\", UserCan(EditPosts), Tasks.list)`."]
}
```

- `source` is where to edit. `remediations` holds the fix: try it before an idea of your own.
- `errors` lists every error, each with its own `source` and `fix`.
- `WPHX2002` is the Haxe compiler's own message: a type error, a wrong name or a null.
- An error without `source`, such as `WPHX3400` or `WPHX5200`: the generated PHP failed a check, and your Haxe may be right. Undo your last change, write it differently, and report a defect of WordPressHx.

Do not edit `.wphx/` or the `scripts` of `package.json`. After changing `wordpress-hx.json`, run `wphx lock`.

## Where things go

| Place | What belongs there | Runs in |
| --- | --- | --- |
| `src/{{PATH}}/Site.hx` | the one declaration of everything the plugin adds | the compiler |
| `src/{{PATH}}/` | server code: route handlers, hook callbacks, loaders, settings, post types, block attributes | PHP |
| `src/{{PATH}}/markup/` | functions that return HTML for the server | PHP |
| `src/{{PATH}}/editor/` | block views and sidebars | the browser |
| `test/{{PATH}}/` | tests | the Haxe interpreter |
| `assets/` | stylesheets | |

The compiler refuses a mix: markup cannot read WordPress, so a loader in the server code reads and passes it records. Server code cannot call markup or editor code. Only `Site.hx` names all three. Every file starts with its package, such as `package {{PACKAGE}}.markup;`.

## The guide

The pages are in `.wphx/runtime/ide/guide/plugin/` and match the installed `wphx`. If the folder is missing, `wphx build` writes it. Read a page before you write that kind of code, and do not guess: this API is not the PHP one.

| Page | Read it for |
| --- | --- |
| `limits.md` | what WordPressHx cannot do yet, and what the compiler does not check: before you plan |
| `declaration.md` | `Site.hx`: each thing that a plugin can add, names and capabilities |
| `data.md` | settings, post types, post meta, taxonomies, records and forms |
| `server.md` | routes, hooks, reading and writing posts, translations, and PHP functions without an API |
| `markup.md` | HTML from the server, and admin pages |
| `blocks.md` | dynamic and static blocks, edit views |
| `haxe.md` | null, text, records and closed sets in Haxe, and tests |

Its examples are one plugin, a task board, that the tests of `wphx` compile, so copy their shape. For a name that is not there, run `grep -rn` in `.wphx/runtime/ide/api/wordpresshx/`: it is the source of the API, with a comment on each name. Git ignores both folders, so a search tool that skips ignored files finds nothing there: open the pages by their path.

## Rules

- If a task needs something that `limits.md` names, stop and say so. Do not invent an API or write PHP into `build/`.
- Do not write `Dynamic`, `Any`, `cast`, `untyped` or `Reflect`. Declare a `typedef` instead.
- Name each escape hatch in your report or pull request, with its reason: every new `Public` route, `extern`, `WithoutPermissionCheck` call, `@:nullSafety(Off)` and declared hook.
