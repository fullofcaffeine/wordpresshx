package fixture.markup;

import fixture.admin.ArchiveTask;
import fixture.admin.Reschedule;
import fixture.admin.TaskRow;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.AdminPage;

/** The body of the task review: two forms for each task. */
final class TaskPage {
	public static function render(tasks:Array<TaskRow>):ServerMarkup {
		return <ul>
			<for {task in tasks}>
				<li>
					<form action={AdminPage.action(Reschedule)}>
						<input type="hidden" name="task" value={task.id}/>
						<input type="text" name="dueDate" value="" aria-label={task.title}/>
						<input type="number" name="hours" value="1" required aria-label="Hours"/>
						<input type="checkbox" name="notify" value="1" aria-label="Notify"/>
						<button>Save</button>
					</form>
					<form action={AdminPage.action(ArchiveTask)}>
						<input type="hidden" name="task" value={task.id}/>
						<button>Archive</button>
					</form>
				</li>
			</for>
		</ul>;
	}
}
