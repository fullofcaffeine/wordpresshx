package fixture.reads;

import wordpresshx.api.Post;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;
import wordpresshx.api.Term;
import wordpresshx.api.Terms;

/**
	Every form of `Posts.find`, `Posts.list`, `Posts.update` and
	`Terms.forPost`, typed before the declaration in `Site` (this module comes
	first): each result has the type that its annotation names.
**/
final class Board {
	public static function one(id:Int):Null<PostOf<Task>> {
		return Posts.find(Task, id);
	}

	public static function due(id:Int):String {
		final task = Posts.find(Task, id);
		return task == null ? "" : task.meta.due;
	}

	public static function every(page:Int, topic:Null<String>, done:Null<Bool>, search:Null<String>):PostList<PostOf<Task>> {
		return Posts.list(Task, {
			status: PostStatus.Draft,
			perPage: 20,
			page: page,
			orderBy: Title,
			order: Asc,
			search: search,
			term: {taxonomy: Topic, slug: topic},
			meta: {done: done}
		});
	}

	public static function byEstimate(estimate:Int):PostList<PostOf<Task>> {
		return Posts.list(Task, {orderBy: MenuOrder, meta: {estimate: estimate}});
	}

	public static function byDue(due:String):PostList<PostOf<Task>> {
		return Posts.list(Task, {meta: {due: due}, status: null});
	}

	public static function notes(label:String):PostList<PostOf<Note>> {
		return Posts.list(Note, {term: {taxonomy: Label, slug: label}});
	}

	public static function posts():PostList<Post> {
		return Posts.list(Post, {orderBy: Date, term: {taxonomy: Topic, slug: "news"}});
	}

	public static function pages():PostList<Post> {
		return Posts.list(Page);
	}

	public static function page(id:Int):Null<Post> {
		return Posts.find(Page, id);
	}

	public static function topics(id:Int):Null<Array<Term>> {
		return Terms.forPost(Topic, Posts.find(Task, id));
	}

	public static function postTopics(id:Int):Null<Array<Term>> {
		return Terms.forPost(Topic, Posts.find(Post, id));
	}

	public static function labels(note:PostOf<Note>):Null<Array<Term>> {
		return Terms.forPost(Label, note);
	}

	public static function reschedule(task:PostOf<Task>, due:String):PostUpdate<Task> {
		return Posts.update(task, {due: due});
	}

	/** A post that may be null, every field, and values that may be null. */
	public static function save(id:Int, due:Null<String>, done:Null<Bool>, estimate:Null<Int>):String {
		return switch Posts.update(Posts.find(Task, id), {estimate: estimate, due: due, done: done}) {
			case Updated(task): task.meta.due + task.meta.estimate;
			case Refused: "refused";
			case Failed: "failed";
		};
	}

	/** Each write below is used: returned from a branch or a closure, collected, or a local. */
	public static function finish(tasks:Array<PostOf<Task>>, unchecked:Bool):Array<PostUpdate<Task>> {
		final finished = [
			for (task in tasks)
				unchecked ? Posts.updateWithoutPermissionCheck(task, {done: true}) : Posts.update(task, {done: true})
		];
		final reopen = (task:PostOf<Task>) -> Posts.update(task, {done: false});
		final first = if (tasks.length > 0) {
			final task = tasks[0];
			reopen(task);
		} else {
			PostUpdate.Refused;
		};
		return finished.concat([first]);
	}
}
