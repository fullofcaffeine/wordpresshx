package fixture.admin;

import wordpresshx.ActionResult;

/** The loader and the actions of the task review. */
final class Tasks {
	public static function open(settings:ReviewSettings):Array<TaskRow> {
		return [{id: 1, title: settings.reviewer}];
	}

	public static function reschedule(form:Reschedule, settings:ReviewSettings):ActionResult {
		return form.dueDate == "" ? {type: Error, message: "Give a date."} : {type: Success, message: "Saved."};
	}

	public static function archive(form:ArchiveTask):ActionResult {
		return {type: Info, message: ""};
	}
}
