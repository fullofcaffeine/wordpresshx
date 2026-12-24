package task.panel;

import wordpresshx.api.Posts;

typedef Planned = {
	final day:Day;
}

/** Reads and writes of chores by their day. */
final class Chores {
	/**
		Plans the chore for `body.day`, when there is one. Gives the title of
		each published chore of that day, with what the read gives for its day.
	**/
	public static function plan(id:Int, body:Planned):Array<String> {
		final saved = Posts.update(Posts.find(Chore, id), {meta: {day: body.day}}).match(Updated(_));
		return [
			for (chore in Posts.list(Chore, {meta: {day: body.day}}))
				chore.title + (saved ? " now " : " ") + switch chore.meta.day {
					case AnyDay: "on any day";
					case Workday: "on a workday";
					case Weekend: "at the weekend";
				}
		];
	}
}
