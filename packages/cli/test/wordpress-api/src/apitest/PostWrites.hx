package apitest;

import wordpresshx.api.Post;
import wordpresshx.api.PostCreate;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostRefusal;
import wordpresshx.api.PostRemoval;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;

/**
	Creates, changes and removes posts with `Posts`, in a fixed order, and
	prints what each call returns after the WordPress calls that it made. The
	stand-in for `current_user_can` allows what `may` lists. The Driver calls
	it last. post-writes.expected.txt holds the lines, reviewed against the
	checks and calls of WordPress 7.0's REST posts controller: a change there
	needs the same review.
**/
final class PostWrites {
	public static function run():Void {
		// Every field: all the checks, by the names that the post type and the taxonomy give, then the post, the terms, the
		// meta, and only then the action after a save.
		may("create_tasks publish_tasks publish_done_tasks assign_topics assign_term:5 assign_term:6 manage_options edit_post_meta:200:_api_test_due edit_post_meta:200:_api_test_estimate");
		created("create", Posts.create(Task, {
			title: "O'Brien \\ \"24\"",
			content: "<p>a\\b</p>",
			slug: "o-brien",
			status: Publish,
			terms: {taxonomy: Topic, slugs: ["kitchen", "sub"]},
			meta: {due: "Monday", estimate: 3}
		}));
		// Without one capability each: nothing is created.
		for (missing in [
			"create_tasks",
			"publish_tasks",
			"publish_done_tasks",
			"assign_topics",
			"assign_term:6",
			"manage_options"
		]) {
			may([
				for (one in [
					"create_tasks",
					"publish_tasks",
					"publish_done_tasks",
					"assign_topics",
					"assign_term:5",
					"assign_term:6",
					"manage_options"
				])
					if (one != missing) one
			].join(" "));
			created("create without " + missing, Posts.create(Task, {
				status: Publish,
				terms: {taxonomy: Topic, slugs: ["kitchen", "sub"]},
				meta: {estimate: 3}
			}));
		}
		// A draft needs no right to publish; one with a slug that waits for review does.
		may("create_tasks");
		created("create a draft", Posts.create(Task, {title: "Draft"}));
		created("create pending with a slug", Posts.create(Task, {status: Pending, slug: "mine"}));
		created("create private", Posts.create(Task, {status: Private}));
		// The post exists when another plugin refuses the field for it, a term is not stored, or WordPress makes no post.
		may("create_tasks");
		created("create with meta, without edit_tasks", Posts.create(Task, {title: "Part", meta: {due: "Monday"}}));
		may("create_tasks edit_tasks");
		created("create, field refused for the post", Posts.create(Task, {title: "Part", meta: {due: "Monday"}}));
		created("create, term not stored", Posts.createWithoutPermissionCheck(Task, {title: "Part", terms: {taxonomy: Topic, slugs: ["lost"]}}));
		created("create, no post", Posts.createWithoutPermissionCheck(Task, {title: "refused by the database"}));
		// Another plugin's error, whose code is no code, and one without any.
		created("create, an error of a plugin", Posts.createWithoutPermissionCheck(Task, {title: "refused by a plugin"}));
		created("create, an error without a code", Posts.createWithoutPermissionCheck(Task, {title: "refused by nobody"}));
		// WordPress answers this before it writes anything, but asks for no permission.
		created("create, empty", Posts.createWithoutPermissionCheck(Task, {title: "empty"}));
		may("");
		created("create, empty, not allowed", Posts.create(Task, {title: "empty"}));
		// A term that does not exist, a scheduled post, and a type or taxonomy that is not registered.
		created("create, unknown term", Posts.createWithoutPermissionCheck(Task, {title: "x", terms: {taxonomy: Topic, slugs: ["nowhere"]}}));
		created("create, empty term", Posts.createWithoutPermissionCheck(Task, {title: "x", terms: {taxonomy: Topic, slugs: [""]}}));
		// Which terms exist is only for a user who may set them, and the slug comes back without what a page could run.
		may("create_tasks");
		created("create, unknown term, not the user's", Posts.create(Task, {title: "x", terms: {taxonomy: Topic, slugs: ["nowhere"]}}));
		may("create_tasks assign_topics");
		created("create, unknown term of a request", Posts.create(Task, {title: "x", terms: {taxonomy: Topic, slugs: ["No Where"]}}));
		created("create, scheduled", Posts.createWithoutPermissionCheck(Task, {title: "x", status: later()}));
		created("create, not on the post type", Posts.createWithoutPermissionCheck(Task, {title: "x", terms: {taxonomy: Label, slugs: []}}));
		Sys.println("create, not registered: " + Posts.createWithoutPermissionCheck(Note, {title: "x"}).match(Refused(NotRegistered)));
		// The same answer for a post that is there and one that is not.
		for (id in [50, 999]) {
			final note:PostOf<Note> = {
				id: id,
				status: Publish,
				title: "",
				slug: "",
				link: "",
				date: PostDate.none(),
				authorId: 0,
				parentId: 0,
				menuOrder: 0,
				modified: PostDate.none(),
				meta: {}
			};
			Sys.println('$id, not registered: ' + [
				Posts.update(note, {title: "x"}).match(Refused(NotRegistered)),
				Posts.trash(note).match(Refused(NotRegistered)),
				Posts.deletePermanently(note).match(Refused(NotRegistered)),
				Posts.restore(Note, id).match(Refused(NotRegistered))
			]);
		}

		// A change of one field, then of the status, which is a change only when it differs.
		may("edit_post:50");
		updated("update the title", Posts.update(task(50), {title: "New \\ 'title'"}));
		updated("update, the same status", Posts.update(task(50), {status: Publish}));
		updated("update to draft", Posts.update(task(50), {status: Draft}));
		updated("update to publish", Posts.update(task(50), {status: Publish}));
		may("edit_post:50 publish_post:50 create_tasks edit_post_meta:50:_api_test_due");
		updated("update to publish with meta, without publish_done_tasks", Posts.update(task(50), {status: Publish, meta: {due: "x"}}));
		updated("update to publish, allowed", Posts.update(task(50), {status: Publish}));
		// Text that no PostStatus names: WordPress would make the first one publish, and move the post to the trash for the second.
		for (status in ["PUBLISH", "trash", ""]) {
			updated("update to the status \"" + status + "\"", Posts.update(task(50), {status: Harness.wordpresshx_status(status)}));
			created("create with the status \"" + status + "\"", Posts.create(Task, {title: "x", status: Harness.wordpresshx_status(status)}));
		}
		updated("update to scheduled", Posts.update(task(50), {title: "x", status: later()}));
		// Another plugin keeps the status: the answer is not a success.
		updated("update, status kept", Posts.update(task(50), {status: Pending}));
		// Terms alone are no save; an empty list needs the taxonomy's capability too.
		updated("update without assign_topics", Posts.update(task(50), {title: "x", terms: {taxonomy: Topic, slugs: []}}));
		may("edit_post:50 assign_topics");
		updated("update without terms", Posts.update(task(50), {terms: {taxonomy: Topic, slugs: []}}));
		updated("update, term not the user's", Posts.update(task(50), {title: "x", terms: {taxonomy: Topic, slugs: ["sub"]}}));
		// The post is saved, a term fails: the save's action runs, and the meta is not written.
		updated("update, term not stored",
			Posts.updateWithoutPermissionCheck(task(50), {title: "Kept", terms: {taxonomy: Topic, slugs: ["lost"]}, meta: {due: "Never"}}));
		updated("update, database", Posts.updateWithoutPermissionCheck(task(50), {title: "refused by the database", meta: {due: "Never"}}));
		updated("update, empty",
			Posts.updateWithoutPermissionCheck(task(50), {title: "empty", terms: {taxonomy: Topic, slugs: ["kitchen"]}, meta: {due: "Never"}}));

		// WordPress's own posts and pages.
		may("edit_post:7");
		final plain = post(7);
		Sys.println("update a post: " + switch Posts.update(plain, {title: "Seven again"}) {
			case Updated(saved): [
					Std.string(saved.id),
					saved.type.toString(),
					saved.status.toString(),
					saved.title
				].join("|");
			case Refused(_): "refused";
			case Failed(failure): "failed, " + failure.code;
		});
		final other:Post = {
			id: 50,
			type: Harness.wordpresshx_type("api_test_task"),
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none()
		};
		Sys.println("update a post whose type is no PostType: " + Posts.updateWithoutPermissionCheck(other, {title: "x"}).match(Refused(NoSuchPost)));
		Sys.println("create a page: " + Posts.createWithoutPermissionCheck(Page, {title: "About"}).match(Created({type: Page, title: "About"})));

		may("");
		removed("trash", Posts.trash(task(50)));
		removed("delete", Posts.deletePermanently(task(50)));
		may("delete_post:50 delete_post:51 delete_post:57 delete_post:58");
		removed("trash, another type", Posts.trash(task(51)));
		removed("trash, a filter keeps it", Posts.trash(task(58)));
		removed("delete, a filter keeps it", Posts.deletePermanently(task(58)));
		removed("trash, allowed", Posts.trash(task(50)));
		removed("trash again", Posts.trash(task(50)));
		removed("delete, allowed", Posts.deletePermanently(task(57)));
		removed("delete a page unchecked", Posts.deletePermanentlyWithoutPermissionCheck(post(7)));
		removed("no post", Posts.trashWithoutPermissionCheck(task(0)));
		removed("no post, checked", Posts.trash(task(0)));
		updated("update, gone meanwhile", Posts.updateWithoutPermissionCheck(task(58), {title: "trashed by a plugin"}));
		// Ten posts that show all ten: the first one, and the nine others in it. harness.php stops after 1000 renderings.
		final content = Posts.renderedContent(task(70));
		Sys.println("ten posts that show each other: " + Harness.wordpresshx_renderings() + " " + content);
	}

	/** The post gets this status and these dates outside of `Posts`. */
	public static function dated(id:Int, status:String, date:String, dateGmt:String):Void {
		Harness.wordpresshx_dated(id, status, date, dateGmt);
	}

	public static function later():PostStatus {
		return Date.now().getTime() > 0 ? Future : Draft;
	}

	public static function task(id:Int):PostOf<Task> {
		return {
			id: id,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none(),
			meta: {}
		};
	}

	public static function post(id:Int):Post {
		return {
			id: id,
			type: Post,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none()
		};
	}

	/** What the stand-in for `current_user_can` allows from here on, each with its arguments. */
	public static function may(allowed:String):Void {
		Harness.wordpresshx_may(allowed);
	}

	public static function created(label:String, result:PostCreate<PostOf<Task>>):Void {
		print(label, switch result {
			case Created(post): "created " + describe(post);
			case Refused(reason): refused(reason);
			case Failed(null, failure): "failed without a post, " + failure.code;
			case Failed(post, failure): "failed, " + failure.code + " " + describe(post);
		});
	}

	public static function updated(label:String, result:PostUpdate<PostOf<Task>>):Void {
		print(label, switch result {
			case Updated(post): "updated " + describe(post);
			case Refused(reason): refused(reason);
			case Failed(failure): "failed, " + failure.code;
		});
	}

	/** Every reason by name, so that a new one stops this compile. */
	static function refused(reason:PostRefusal):String {
		return "refused, " + switch reason {
			case NotAllowed: "not allowed";
			case NoSuchPost: "no such post";
			case NoSuchTerm(slug, taxonomy): 'no term "$slug" of $taxonomy';
			case EmptyPost: "empty post";
			case WrongStatus: "wrong status";
			case InvalidDate: "invalid date";
			case MissingDate: "missing date";
			case DatePassed: "date passed";
			case DateAhead: "date ahead";
			case NotInTrash: "not in the trash";
			case WrongAuthor: "wrong author";
			case WrongParent: "wrong parent";
			case WrongImage: "wrong image";
			case NoTrash: "no trash";
			case NotRegistered: "not registered";
		};
	}

	public static function removed(label:String, result:PostRemoval):Void {
		print(label, switch result {
			case Removed: "removed";
			case Refused(reason): refused(reason);
			case Failed: "failed";
		});
	}

	static function print(label:String, answer:String):Void {
		Sys.println(label + ": " + answer + Harness.wordpresshx_since());
	}

	static function describe(post:PostOf<Task>):String {
		return [
			Std.string(post.id),
			post.status.toString(),
			post.title,
			post.slug,
			post.meta.due
		].join("|");
	}
}

/** Functions of harness.php. */
@:phpGlobal
private extern class Harness {
	static function wordpresshx_status(status:String):PostStatus;

	static function wordpresshx_type(type:String):PostType;

	static function wordpresshx_dated(id:Int, status:String, date:String, dateGmt:String):Void;

	/** How many posts of the ten were rendered. */
	static function wordpresshx_renderings():Int;

	static function wordpresshx_may(allowed:String):Void;

	/** The writes and permission checks since the last call, one per line. */
	static function wordpresshx_since():String;
}
