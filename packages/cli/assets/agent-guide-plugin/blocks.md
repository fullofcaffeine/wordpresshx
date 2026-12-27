# Blocks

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

A block view can use only these components of WordPress: `Button`, `Notice`, `PanelBody`, `PlainText`, `SelectControl`, `TextControl`, `ToggleControl`. HTML, your own components and React hooks work too.

Editor code reads a route with `Rest.use(Tasks.find, {id: 3})`: `switch` over `Loading`, `Failed(error)` and `Loaded(task)`.

A view can also use an npm package: run `npm install chart-kit`, and declare in `editor/ChartKit.hx` `@:jsRequire("chart-kit", "Sparkline") extern function Sparkline(props:{values:Array<Float>}):BrowserNode;`. If `WPHX3511` refuses its license, ask before you add an exception.
