package fixture.reads;

import wordpresshx.api.Post;
import wordpresshx.api.PostCreate;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostRemoval;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;
import wordpresshx.api.RenderedContent;
import wordpresshx.api.Term;
import wordpresshx.api.Terms;

/**
	Every form of the reads and writes of `Posts` and of `Terms.forPost`,
	typed before the declaration in `Site` (this module comes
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

	/** By a slug or by one meta value, which may be null. */
	public static function byKey(slug:Null<String>, estimate:Null<Int>):Array<Null<PostOf<Task>>> {
		return [
			Posts.find(Task, {slug: slug}),
			Posts.find(Task, {meta: {estimate: estimate}}),
			Posts.findWithoutPermissionCheck(Task, {meta: {done: true}})
		];
	}

	public static function corePageByKey(id:Int):Array<Null<Post>> {
		return [
			Posts.find(Page, {slug: "about"}),
			Posts.findWithoutPermissionCheck(Page, {slug: "about"}),
			Posts.findWithoutPermissionCheck(Post, id)
		];
	}

	public static function uncheckedNote(id:Int):Null<PostOf<Note>> {
		return Posts.findWithoutPermissionCheck(Note, id);
	}

	public static function drafts():PostList<PostOf<Task>> {
		return Posts.listWithoutPermissionCheck(Task, {status: Draft, perPage: 100, meta: {done: false}});
	}

	public static function privatePages(status:PostStatus):PostList<Post> {
		return Posts.listWithoutPermissionCheck(Page, {status: status});
	}

	/** Of a post that may be null, and of WordPress's own. */
	public static function content(task:Null<PostOf<Task>>, post:Post):Array<Null<String>> {
		return [
			Posts.storedContent(task),
			Posts.storedContentWithoutPermissionCheck(task),
			Posts.storedContent(post)
		];
	}

	public static function shown(task:PostOf<Task>, post:Null<Post>):Array<RenderedContent> {
		final content = Posts.renderedContent(post);
		return [Posts.renderedContent(task) ?? Posts.noContent()].concat(content == null ? [] : [content]);
	}

	public static function link(id:Int):String {
		final page = Posts.find(Page, id);
		return page == null ? "" : page.link;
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

	public static function reschedule(task:PostOf<Task>, due:String):PostUpdate<PostOf<Task>> {
		return Posts.update(task, {meta: {due: due}});
	}

	/** A post that may be null, every field, and values that may be null. */
	public static function save(id:Int, due:Null<String>, done:Null<Bool>, estimate:Null<Int>):String {
		return switch Posts.update(Posts.find(Task, id), {meta: {estimate: estimate, due: due, done: done}}) {
			case Updated(task): task.meta.due + task.meta.estimate;
			case Refused(_): "refused";
			case Failed(failure): "failed " + failure.code;
		};
	}

	/** Each write below is used: returned from a branch or a closure, collected, or a local. */
	public static function finish(tasks:Array<PostOf<Task>>, unchecked:Bool):Array<PostUpdate<PostOf<Task>>> {
		final finished = [
			for (task in tasks)
				unchecked ? Posts.updateWithoutPermissionCheck(task, {meta: {done: true}}) : Posts.update(task, {meta: {done: true}})
		];
		final reopen = (task:PostOf<Task>) -> Posts.update(task, {meta: {done: false}});
		final first = if (tasks.length > 0) {
			final task = tasks[0];
			reopen(task);
		} else {
			PostUpdate.Refused(NotAllowed);
		};
		return finished.concat([first]);
	}

	/** Every field, the name of the new post, and the post of a create that stopped halfway. */
	public static function add(title:String, topic:Null<Array<String>>, status:Null<PostStatus>):Int {
		return switch Posts.create(Task, {
			title: title,
			content: "<!-- wp:paragraph --><p>New</p><!-- /wp:paragraph -->",
			slug: null,
			status: status,
			terms: {taxonomy: Topic, slugs: topic},
			meta: {estimate: 2, done: false}
		}) {
			case Created(task): task.id + task.meta.estimate;
			case Refused(_) | Failed(null, _): 0;
			case Failed(task, _): -task.id;
		};
	}

	/** The fields that only some plugins write, each of which may be null, and a status that is known when the code runs. */
	public static function schedule(note:PostOf<Note>, page:Post, text:String, author:Null<Int>, image:Null<Int>):Array<Bool> {
		final date = PostDate.site(text);
		return [
			Posts.update(note,
				{
					excerpt: "Short",
					status: date.isFuture() ? Future : Publish,
					date: date,
					author: author,
					parent: null,
					featuredImage: image
				}).match(Updated(_)),
			Posts.update(page, {parent: 0, featuredImage: 0, date: PostDate.gmt(page.dateGmt)}).match(Updated(_)),
			Posts.create(Post, {
				title: text,
				status: Future,
				date: PostDate.at(Date.now()),
				terms: [
					{taxonomy: Category, slugs: ["news"]},
					{taxonomy: Tag, slugs: []},
					{taxonomy: Topic, slugs: null}
				]
			}).match(Created(_))
		];
	}

	/** Back from the trash, of the plugin's type and of WordPress's. */
	public static function restore(id:Int):Array<String> {
		final note:PostUpdate<PostOf<Note>> = Posts.restore(Note, id);
		final page:PostUpdate<Post> = Posts.restoreWithoutPermissionCheck(Page, id);
		return [
			switch note {
				case Updated(post):
					post.title;
				case Refused(_) | Failed(_):
					"";
			},
			page.match(Updated(_)) ? "page" : ""
		];
	}

	/** WordPress's own taxonomies in the reads. */
	public static function news(post:Post):Array<Term> {
		final found = Posts.list(Post, {term: {taxonomy: Category, slug: "news"}});
		return (Terms.forPost(Tag, post) ?? []).concat([for (each in found.posts) for (term in Terms.forPost(Category, each) ?? []) term]);
	}

	/** A type without post meta, and one term list for each taxonomy, given as a list. */
	public static function addNote(label:String):PostCreate<PostOf<Note>> {
		return Posts.create(Note, {title: label, terms: [{taxonomy: Label, slugs: [label]}]});
	}

	/** WordPress's own posts and pages. */
	public static function corePosts(post:Post):Array<Bool> {
		return [
			Posts.create(Page, {title: "About", status: Draft}).match(Created(_)),
			Posts.createWithoutPermissionCheck(Post, {title: "News", terms: {taxonomy: Topic, slugs: []}}).match(Created({type: Post})),
			Posts.update(post, {
				title: "New title",
				content: "",
				slug: "new",
				status: Private
			}).match(Updated(_)),
			Posts.trash(post) == Removed
		];
	}

	public static function remove(task:Null<PostOf<Task>>, note:PostOf<Note>):Array<PostRemoval> {
		return [
			Posts.trash(task),
			Posts.trashWithoutPermissionCheck(note),
			Posts.deletePermanently(note),
			Posts.deletePermanentlyWithoutPermissionCheck(task)
		];
	}
}
