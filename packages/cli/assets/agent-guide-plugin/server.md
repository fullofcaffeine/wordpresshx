# Routes, hooks, loaders, reads and writes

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

## Code that WordPressHx has no API for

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
