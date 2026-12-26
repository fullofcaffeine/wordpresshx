# Working on {{NAME}}

`wphx new plugin {{SLUG}}` wrote these instructions for coding agents, for `wphx` {{VERSION}} and WordPress profile `{{PROFILE}}`. The file is yours: no command changes it.

This WordPress plugin is written in Haxe with WordPressHx. `wphx` checks the Haxe and generates PHP, JavaScript, `block.json` and a plugin ZIP. Edit only the Haxe: a build replaces everything in `build/` and `dist/`.

## The loop

1. Change the Haxe in `src/`.
2. Run `wphx check --json` after each small change. It writes no files. Repair the first error, then run it again.
3. Run `wphx test` when you changed plain logic. It runs `test/**/*Test.hx` without WordPress, so a test cannot call an `extern`, `Posts`, `SiteInfo`, the markup package or the editor package. For a rule that also runs in the browser, use `wphx test --targets interp,php,node`: PHP and JavaScript differ, such as on the length of an emoji.
4. Run `wphx build` when the task is done. It writes `build/wordpress/{{SLUG}}/` and `dist/{{SLUG}}.zip`.
5. Run `wphx dev` to try the plugin in a local WordPress. It needs Docker, prints the address and the admin password, and rebuilds on each save until you stop it, so start it in the background. `wphx dev --services=none` only rebuilds.

`wphx check --json` prints one JSON object per line. An error has `"event": "diagnostic"` and this `payload.diagnostic`:

```json
{
  "code": "WPHX7202",
  "source": {"path": "src/{{PATH}}/Site.hx", "origin": "project", "line": 23, "column": 4, "endLine": 23, "endColumn": 34},
  "problem": "`Rest.get` route `GET {{SLUG}}/v1/tasks` declares no permission.",
  "remediations": ["Pass `Public` or `UserCan` as the second argument, such as `Rest.get(\"/tasks\", UserCan(EditPosts), Tasks.list)`."],
  "reference": "https://github.com/fullofcaffeine/wordpresshx/blob/main/packages/cli/README.md#wphx7202"
}
```

- `source` is where to edit. `WPHX3400` has none: the generated PHP failed a check. Undo your last change, write it differently, and report a defect of WordPressHx.
- `remediations` holds the fix. Try it before your own ideas.
- `errors` lists every error, each with its own `source` and `fix`.
- `reference` is a command, or a section of a long README: open only that.
- `WPHX2002` is the Haxe compiler's own message: a type error, a wrong name or a null.

Do not edit `wordpress-hx.json`, `.wphx/` or the `scripts` of `package.json`; `wphx` owns them.

Editor code can use an npm package: run `npm install chart-kit`, and declare in `editor/ChartKit.hx` `@:jsRequire("chart-kit", "Sparkline") extern function Sparkline(props:{values:Array<Float>}):BrowserNode;`. If `WPHX3511` refuses its license, ask before you add an exception.

## Where things go

| Place | What belongs there | Runs in |
| --- | --- | --- |
| `src/{{PATH}}/Site.hx` | the one declaration of everything the plugin adds | the compiler |
| `src/{{PATH}}/` | server code: route handlers, hook callbacks, loaders, settings, post types, block attributes | PHP |
| `src/{{PATH}}/markup/` | functions that return HTML for the server | PHP |
| `src/{{PATH}}/editor/` | block views and sidebars | the browser |
| `test/{{PATH}}/` | tests | the Haxe interpreter |
| `assets/` | stylesheets | |

The compiler refuses a mix:

- Markup cannot read WordPress. A loader in the server code reads, and passes it records.
- Server code cannot call markup or editor code. Only `Site.hx` names all three.
- Every file starts with its package, such as `package {{PACKAGE}}.markup;`. Haxe finds a class of the parent package without an import, when its file has its name. `markup/import.hx` and `editor/import.hx` hold the imports of their packages.

## API card

The examples are one plugin, a task board, and they compile: copy their shape. For any other name, search `.wphx/runtime/ide/api/wordpresshx/`, the commented source of the API. Do not guess.

### The declaration

Every field is optional.

```haxe
// src/{{PATH}}/Site.hx
package {{PACKAGE}};

import {{PACKAGE}}.editor.*;
import {{PACKAGE}}.markup.*;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

final class Site {
	public static final definition = WordPress.plugin({
		description: "A small task board.",
		settings: [SettingsPage.of(BoardSettings, {title: "Task board", sanitize: {heading: Tasks.cleanLine}})],
		postTypes: [
			PostTypes.of(Task, {name: "board_task", plural: "Tasks", supports: [Title, Editor], sanitize: {due: Tasks.cleanLine}, auth: {estimate: ManageOptions}})
		],
		taxonomies: [Taxonomies.of(Topic, {name: "board_topic", postTypes: [Task], hierarchical: true})],
		hooks: [
			Hook.action(PostTypes.afterSave(Task), Tasks.onSave),
			Hook.filter(CoreHooks.excerptLength, Tasks.excerptWords, Priority.of(20)),
			Hook.action(BoardHooks.moved, Tasks.onMoved)
		],
		routes: [
			Rest.get("/tasks", Public, Tasks.list),
			Rest.get("/tasks/{id}", Public, Tasks.find),
			Rest.post("/tasks", UserCan(EditPosts), Tasks.add)
		],
		notices: [AdminNotice.of(Tasks.missingHeading, {type: Warning, capability: ManageOptions, screens: [Dashboard]})],
		adminPages: [AdminPage.of(TaskPage.render, {title: "Open tasks", capability: EditOthersPosts, load: Tasks.open, actions: [Tasks.reschedule]})],
		blocks: [
			Blocks.dynamicBlock(TaskList, {
				title: "Task list",
				category: Widgets,
				edit: TaskListEditor.edit,
				load: Tasks.forBlock,
				render: TaskListView.render
			}),
			Blocks.staticBlock(Note, {title: "Note", category: Text, edit: NoteViews.edit, save: NoteViews.save})
		],
		editor: [Editor.metaPanel(Task, {title: "Task details"})]
	});
}
```

Each function that `Site.hx` names is a `public static function` of a `final class` with the name of its file, never of an `enum abstract`.

Settings pages appear under Settings, admin pages under Tools. The capabilities are `Read`, `EditPosts`, `PublishPosts`, `UploadFiles`, `EditOthersPosts`, `EditPages`, `ModerateComments`, `ManageCategories`, `ManageOptions`, `ListUsers`, `EditThemeOptions` and `ActivatePlugins`. Another is `Capability.custom("manage_tasks")`, which nobody but a multisite's super admin has until another plugin or `wp cap add administrator manage_tasks` grants it. Test it with an ordinary administrator.

Names that WordPress stores come from class names and the slug: `Task` would be the post type `{{OPTION_PREFIX}}task`, at most 20 characters, unless `name` is given; `Note` is the block `{{SLUG}}/note`. Renaming such a class orphans stored data.

Other fields: `version`, `author`, `license`, `restNamespace`, `onActivate`, `onDeactivate`, `onUninstall`, `keepDataOnUninstall`. `editor` also takes `Editor.sidebar(MySidebar.render, {title: "..."})`.

### Settings

One class is one page. Each field is one option: a `String` gives a text field, a `Bool` a checkbox. A route handler, hook callback, render function or notice gets the values when it takes the class as its last parameter.

```haxe
// src/{{PATH}}/BoardSettings.hx
package {{PACKAGE}};

@:structInit final class BoardSettings {
	@:label("Heading") public final heading = "Tasks";
	@:label("Show due dates") public final showDue = true;
}
```

### Post types, post meta and taxonomies

Each field of the class is one meta value: `String`, `Int` or `Bool`. For a closed set, store a `String` and parse it, as `Effort` below does. All meta of a published post is public in the REST API. `auth` names the capability that a field needs besides the right to edit the post. A taxonomy is an empty class. `Post`, `Page`, `Category` and `Tag` are WordPress's own.

```haxe
// src/{{PATH}}/Task.hx
package {{PACKAGE}};

@:structInit final class Task {
	@:label("Due date") public final due = "";
	public final done = false;
	public final estimate = 1;
}
```

```haxe
// src/{{PATH}}/Topic.hx
package {{PACKAGE}};

@:structInit final class Topic {}
```

### Records and forms

A record for the markup package is a `typedef` in a file of its own, with `String`, `Int` and `Bool` fields. A link is a `ValidatedUrl`; assign it a post's `link`.

```haxe
// src/{{PATH}}/TaskRow.hx
package {{PACKAGE}};

import wordpress.hx.output.ValidatedUrl;

typedef TaskRow = {
	final id:Int;
	final title:String;
	final due:String;
	final link:ValidatedUrl;
}
```

A form of an admin page is a class whose fields have no defaults. `PostOf<Task>` is a post: the generated PHP first checks that it exists and that this user may edit it. An `Int` ID gets no such check. An `Int` field takes `<input type="number" required>`.

```haxe
// src/{{PATH}}/Reschedule.hx
package {{PACKAGE}};

import wordpresshx.api.PostOf;

@:structInit final class Reschedule {
	public final task:PostOf<Task>;
	public final due:String;
}
```

### Routes, hooks, loaders, reads and writes

A route is at `/wp-json/{{SLUG}}/v1/...`. Its handler takes the path values by name, `query`, `body`, then settings. A wrong type is refused with 400 before your code runs. An answer is a record or an `Array`; a null record answers 404. For a list that can answer 404, return a nullable record that holds the list. A handler cannot choose another status.

`Hooks` and `CoreHooks` hold WordPress's hooks in camel case: `save_post` is `CoreHooks.savePost`. A callback takes the first arguments that it needs. A post is a `wordpresshx.api.HookPost`: `post.as(Task)` may be null and, during a save, hold old meta, unlike `PostTypes.afterSave(Task)`. Declare any other hook as a typed field. Your own names start with the slug, and only those can be fired: an action with `fire`, a filter with `apply`. Compare the types of another plugin's hook with its PHP.

```haxe
// src/{{PATH}}/BoardHooks.hx
package {{PACKAGE}};

import wordpresshx.WordPress;

final class BoardHooks {
	/** For other plugins: a task has another due date. */
	public static final moved:ActionHook<(taskId:Int, due:String) -> Void> = Hook.declareAction("{{OPTION_PREFIX}}moved");
}
```

```haxe
// src/{{PATH}}/Tasks.hx
package {{PACKAGE}};

import wordpresshx.ActionResult;
import wordpresshx.I18n.*;
import wordpresshx.api.*;

/** GET /tasks?page=2&topic=kitchen */
typedef TaskQuery = {
	@:default(1) final page:Int;
	final ?topic:String;
}

/** The JSON body of POST /tasks. */
typedef NewTask = {
	final title:String;
	final ?due:String;
}

/** An answer cannot hold a `ValidatedUrl`. */
typedef TaskAnswer = {
	final id:Int;
	final title:String;
	final link:String;
}

final class Tasks {
	public static function list(query:TaskQuery):Array<TaskAnswer> {
		final tasks = Posts.list(Task, {
			page: query.page,
			perPage: 20,
			orderBy: Title,
			order: Asc,
			term: {taxonomy: Topic, slug: query.topic}, // a null slug: no filter
			meta: {done: false}
		});
		return [for (task in tasks) answer(task)];
	}

	public static function find(id:Int):Null<TaskAnswer> {
		final task = Posts.find(Task, id);
		return task == null ? null : answer(task);
	}

	public static function add(body:NewTask):Null<TaskAnswer> {
		return switch Posts.create(Task, {title: body.title, status: Draft, meta: {due: body.due}}) {
			case Created(task): answer(task);
			case Refused(_): null; // nothing was written; the client gets a 404
			case Failed(_, _): null; // WordPress stopped, perhaps after a part
		};
	}

	/** Loads the admin page. */
	public static function open():Array<TaskRow> {
		return [for (task in Posts.list(Task, {status: [Publish, Draft], meta: {done: false}})) row(task)];
	}

	/** Runs when the form of the admin page is sent. */
	public static function reschedule(form:Reschedule):ActionResult {
		return switch Posts.update(form.task, {meta: {due: form.due}}) {
			case Updated(task):
				BoardHooks.moved.fire(task.id, task.meta.due);
				{type: Success, message: tr('${task.title} is due ${task.meta.due}.')};
			case Refused(_) | Failed(_): {type: Error, message: tr("The task was not changed.")};
		};
	}

	/** Loads the task list block. */
	public static function forBlock(block:TaskList):Array<TaskRow> {
		return [for (task in Posts.list(Task, {perPage: block.count})) row(task)];
	}

	public static function onSave(postId:Int, update:Bool):Void {
		WordPressFunctions.forget("board_count");
	}

	public static function onMoved(taskId:Int):Void {
		WordPressFunctions.forget("board_count");
	}

	public static function excerptWords(length:Int):Int {
		return length > 30 ? 30 : length;
	}

	/** An empty text shows no notice. */
	public static function missingHeading(settings:BoardSettings):String {
		return settings.heading == "" ? tr("The task board has no heading.") : "";
	}

	public static function cleanLine(value:String):String {
		return StringTools.trim(value.substr(0, 80));
	}

	static function answer(task:PostOf<Task>):TaskAnswer {
		return {id: task.id, title: task.title, link: task.link};
	}

	static function row(task:PostOf<Task>):TaskRow {
		return {id: task.id, title: task.title, due: task.meta.due, link: task.link};
	}
}
```

- Reads run as the current user: a visitor gets published posts only. Use the `WithoutPermissionCheck` variants only in code without a user, such as an import, or to store what a visitor sends, in a post type with `hiddenFromVisitors: true`.
- `Posts.create`, `update`, `trash`, `restore` and `deletePermanently` check the user's rights and return an answer that you must use. An update keeps a field that is left out or null.
- Other options of a list: `status` (one, or several: `[Draft, Pending]`; default `Publish`), `orderBy` (`Date`, `Modified`, `Title`, `MenuOrder`; default `Date`), `order` (default `Desc`), `ids` (keeps their order), `exclude`, `author`, `parent`, `search`. `perPage` is at most 100, default 10.
- `post.title` is the stored title, before the filters of `the_title`. So such a filter may read posts, and your routes and loaders add their own decoration.
- Also: `Posts.listAll`, `Posts.listWithTotal`, `Posts.renderedContent(post)`, `Terms.forPost(Topic, post)`, `SiteInfo.name()`.
- `tr("...")` and `trn(count, "one", "many")` translate. The text must be a literal; `'...${name}...'` is one.

### Admin pages and server HXX

Server HXX is HTML in a function that returns `ServerMarkup`. The compiler picks the escaping for each place.

```haxe
// src/{{PATH}}/markup/TaskPage.hx
package {{PACKAGE}}.markup;

import wordpresshx.WordPress.AdminPage;
import wordpresshx.WordPress.PostTypes;

final class TaskPage {
	public static function render(tasks:Array<TaskRow>):ServerMarkup {
		return <div>
			<p><a href={PostTypes.newUrl(Task)}>{tr("Add a task")}</a></p>
			<for {task in tasks}>
				<form action={AdminPage.action(Reschedule)} aria-label={task.title}>
					<strong>{task.title}</strong>
					<input type="hidden" name="task" value={task.id}/>
					<input type="text" name="due" value={task.due} aria-label={tr("Due date")}/>
					<button class="button">{tr("Save")}</button>
				</form>
			</for>
		</div>;
	}
}
```

- Write `class`, not `className`. In the editor package it is `className`.
- `{value}` takes a `String`, an `Int` or `ServerMarkup`. A `String` is always text; it can never become HTML.
- `<if {test}>...<elseif {test}>...<else>...</if>` and `<for {item in items}>...</for>` are the control tags. The test is a `Bool`: write `text != ""`, not `text`.
- `href` and `src` take a literal such as `"https://example.com/"`, or a `ValidatedUrl`.
- Not accepted: `style`, `onclick`, `<script>`, `<textarea>`, `<select>`. Put CSS in `assets/` and name it in the block's `style` field: `style: "assets/board.css"`.
- An `<input>` in a form needs a label, and an `<img>` an `alt`. A typed form has one control for each field of its class.
- `Markup.empty()` is no output. A filter of a `String` may return markup: name a function of this package in `Hook.filter`.

### Blocks

A dynamic block draws its HTML on the server for each request. Its attributes are a class with a default for each field (`String`, `Int` or `Bool`). `render` takes the attributes, then what `load` returned, then settings.

```haxe
// src/{{PATH}}/TaskList.hx
package {{PACKAGE}};

@:structInit final class TaskList {
	public final heading = "Next tasks";
	public final count = 5;
}
```

```haxe
// src/{{PATH}}/markup/TaskListView.hx
package {{PACKAGE}}.markup;

final class TaskListView {
	public static function render(block:TaskList, tasks:Array<TaskRow>, settings:BoardSettings):ServerMarkup {
		return <section class="task-list">
			<h2>{block.heading}</h2>
			<if {tasks.length == 0}>
				<p>{tr("Nothing to do.")}</p>
			<else>
				<ul>
					<for {task in tasks}>
						<li><a href={task.link}>{task.title}</a><if {settings.showDue}> <small>{task.due}</small></if></li>
					</for>
				</ul>
			</if>
		</section>;
	}
}
```

```haxe
// src/{{PATH}}/editor/TaskListEditor.hx
package {{PACKAGE}}.editor;

final class TaskListEditor {
	public static function edit(props:EditProps<TaskList>):BrowserNode {
		final attributes = props.attributes;
		return <div {...BlockProps.edit({className: "task-list"})}>
			<PlainText ariaLabel={tr("Heading")} value={attributes.heading} onChange={next -> EditAttributes.set(props, {heading: next})}/>
			<Button onClick={_ -> EditAttributes.set(props, {count: attributes.count + 1})}>{tr("Show one more")}</Button>
			{ServerPreview.of(props)}
		</div>;
	}
}
```

`ServerPreview` shows the HTML that `render` returns for the current attributes.

A static block saves its HTML in the post. A change of `save` makes stored blocks invalid, unless `deprecations` has the old form. `save` may only read its props: no `tr`, no state.

```haxe
// src/{{PATH}}/editor/Note.hx
package {{PACKAGE}}.editor;

@:structInit final class Note {
	public final message = "";
}
```

```haxe
// src/{{PATH}}/editor/NoteViews.hx
package {{PACKAGE}}.editor;

final class NoteViews {
	public static function edit(props:EditProps<Note>):BrowserNode {
		final preview = useState(false);
		return <aside {...BlockProps.edit({className: "note"})}>
			<PanelBody title={tr("Note")}>
				<TextControl __next40pxDefaultSize={true} label={tr("Text")} value={props.attributes.message} onChange={next -> EditAttributes.set(props, {message: next})}/>
				<ToggleControl label={tr("Preview")} checked={preview.value} onChange={next -> preview.set(next)}/>
			</PanelBody>
			<if {preview.value}><Notice status={Info}>{props.attributes.message}</Notice></if>
		</aside>;
	}

	public static function save(props:SaveProps<Note>):BrowserNode {
		return <aside {...BlockProps.save({className: "note"})}><p>{props.attributes.message}</p></aside>;
	}
}
```

A block view can use only these components of WordPress: `Button`, `Notice`, `PanelBody`, `PlainText`, `TextControl`, `ToggleControl`. HTML, your own components and React hooks work too.

### Code that WordPressHx has no API for

Declare the PHP function in an `extern` class, and call it from one place, never in a static field's initial value. A test that reaches it fails.

```haxe
// src/{{PATH}}/WordPressFunctions.hx
package {{PACKAGE}};

/** Nobody checks these signatures: compare them with the PHP. */
@:phpGlobal private extern class Native {
	static function delete_transient(name:String):Bool;
}

final class WordPressFunctions {
	public static function forget(name:String):Bool {
		return Native.delete_transient(name);
	}
}
```

For a function or class of another plugin, also name the PHP file that declares it, by its path from the project root: `WordPress.plugin({externPhp: ["../old-shop/old-shop.php"], ...})`. `wphx` only reads the file, so that `wphx check` finds a misspelt or removed name (`WPHX3404`). The call is a PHP error where that plugin is not active.

### Tests

A test is a public static function without parameters, in a class whose name ends with `Test`. It fails when it throws; there is no assertion library.

```haxe
// test/{{PATH}}/TasksTest.hx
package {{PACKAGE}};

final class TasksTest {
	public static function cleanLineTrims():Void {
		final line = Tasks.cleanLine("  Buy milk ");
		if (line != "Buy milk") {
			throw new haxe.Exception('expected Buy milk, got $line');
		}
	}
}
```

## Haxe for PHP and TypeScript developers

```haxe
// src/{{PATH}}/Effort.hx
package {{PACKAGE}};

/** Like a TypeScript union of strings. */
enum abstract Effort(String) {
	final Low = "low";
	final High = "high";

	public static function parse(text:String):Null<Effort> {
		return switch text {
			case "low": Low;
			case "high": High;
			case _: null;
		};
	}
}
```

- **Null.** Only `Null<T>` and `?field` can be null, and the compiler refuses to use one untested. Test a local variable with `if (x == null) return ...;`, or write `x ?? other` or `x?.field`. A test stored in a variable does not count.
- **Text.** Only single quotes interpolate: `'$name'`, `'${a.b}'`. `"$name"` prints the dollar sign, without an error.
- **Enum abstract.** Its constants need no prefix where the type is known: `status: Draft`. A `String` becomes one only through a function such as `parse`.
- **Record classes.** `@:structInit` lets you write `{count: 3}` where the class is expected; other fields keep their defaults.
- **Everything is an expression.** `switch` and `if` return values. `switch` has no `break`, and must name every case of an enum.
- **No untyped code.** Do not write `Dynamic`, `Any`, `cast`, `untyped` or `Reflect`. Declare a `typedef` instead.
- **Numbers.** `Int` has 32 bits, and `/` gives a `Float`: use `Std.int(a / b)`. `Std.parseInt` gives `Null<Int>`.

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
