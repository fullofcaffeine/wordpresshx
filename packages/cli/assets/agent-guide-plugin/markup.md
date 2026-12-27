# HTML from the server, and admin pages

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
