# The declaration: `Site.hx`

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
