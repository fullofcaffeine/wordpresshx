package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.hxx._internal.FormTarget;
import wordpress.hx.output.Url;

/** One todo with its due date. */
typedef DueTodo = {
	final id:Int;
	final title:String;
	final due:String;
	final notify:Bool;
}

/** A native table with a typed form in each row: the form's target, nonce and hidden fields come from the compiler. */
class TodoForm {
	public static function table(todos:Array<DueTodo>):ServerMarkup {
		return <table class="widefat striped">
			<caption>Open todos</caption>
			<thead><tr><th scope="col">Todo</th><th scope="col" colspan={2}>Due</th></tr></thead>
			<tbody>
				<for {todo in todos}>
					<tr data-todo={todo.id}>
						<th scope="row">{todo.title}</th>
						<td>
							<form class="todo-due" action={FormTarget.of("todo-reschedule", Reschedule)}>
								<input type="hidden" name="todo" value={todo.id}/>
								<input type="date" name="due" min="2026-01-01" max="2035-12-31" value={todo.due} aria-label="Due date"/>
								<if {todo.notify}>
									<input type="checkbox" name="notify" value="1" aria-label="Notify" checked/>
								<else>
									<input type="checkbox" name="notify" value="1" aria-label="Notify"/>
								</if>
								<button class="button">Save</button>
							</form>
						</td>
					</tr>
				</for>
			</tbody>
		</table>;
	}

	/** Two inputs with a label each: one around the input, one that names its id. **/
	public static function filter():ServerMarkup {
		return <form action={Url.literal("/todos")}>
			<label for="todo-words">Words</label>
			<input type="search" id="todo-words" name="words"/>
			<label><input type="checkbox" name="late" value="1"/>Late only</label>
			<input type="submit" value="Filter"/>
			<input type="button" value="Preview"/>
		</form>;
	}
}
