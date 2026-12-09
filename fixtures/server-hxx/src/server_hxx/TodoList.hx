package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

/** The state of a todo row: a closed enum abstract, so each value is one of these. */
enum abstract TodoState(String) {
	final Open = "open";
	final Done = "done";

	public inline function toString():String {
		return this;
	}
}

/** One row of a todo list, as a record. */
typedef TodoRow = {
	final id:Int;
	final title:String;
	final state:TodoState;
}

/** Server HXX with conditional markup, lists, and Int values in text. */
class TodoList {
	/** A list of titles, an Int count, and conditional markup around both. */
	public static function list(heading:String, titles:Array<String>, remaining:Int, showDone:Bool):ServerMarkup {
		return <section class="todo-list">
			<h2>{heading} ({remaining} left)</h2>
			<if {remaining == 0}>
				<p class="empty">All done</p>
			<else>
				<ul>
					<for {title in titles}>
						<li class="todo" data-title={title}>{title}</li>
					</for>
				</ul>
			</if>
			<if {showDone}><a href="/todos?view=done">Show done</a></if>
		</section>;
	}

	/** An elseif chain whose conditions compare Strings. */
	public static function badge(state:String, label:String):ServerMarkup {
		return <span class="badge">
			<if {state == "done"}>Done: {label}<elseif {state == "late"}><strong>Late:</strong> {label}<else>{label}</if>
		</span>;
	}

	/** The expression forms `{if (c) a else b}` and `{for (x in xs) x}`; each value is escaped by its own type. */
	public static function summary(remaining:Int, label:String, tags:Array<String>):ServerMarkup {
		return <p class="summary">{if (remaining > 0) remaining else label}: {for (tag in tags) tag}</p>;
	}

	/** A <for> inside another <for>, whose body reads both variables. */
	public static function grid(rows:Array<String>, columns:Array<String>):ServerMarkup {
		return <div class="grid">
			<for {row in rows}>
				<ul data-row={row}><for {column in columns}><li>{row}-{column}</li></for></ul>
			</for>
		</div>;
	}

	/**
		A <for> over a list of records: each row's fields in text and
		attributes, its enum field compared with a constant and written as
		its value, and the list's length for the empty state.
	 */
	public static function rows(heading:String, rows:Array<TodoRow>):ServerMarkup {
		return <section class="todo-rows">
			<h2>{heading} ({rows.length})</h2>
			<if {rows.length == 0}>
				<p class="empty">Nothing yet</p>
			<else>
				<ol>
					<for {row in rows}>
						<li data-state={row.state.toString()}>{row.id}. {row.title}<if {row.state == Done}> <em>done</em></if></li>
					</for>
				</ol>
			</if>
		</section>;
	}

	/** A loop body that reads a Bool and an Int parameter, contains a conditional, and calls another markup function. */
	public static function tags(tags:Array<String>, highlight:Bool, limit:Int):ServerMarkup {
		return <div class="tags" data-limit="fixed">
			<for {tag in tags}>
				<if {highlight}><strong>{tag}</strong><else><span>{tag}</span></if>
				<small>{limit}</small>
				{TodoCard.card(tag, tag)}
			</for>
		</div>;
	}
}
