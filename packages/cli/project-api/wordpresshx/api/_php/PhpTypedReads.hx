package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import php.NativeIndexedArray;
import php.SuperGlobal;
import wordpresshx.api.Post;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostOrderBy;
import wordpresshx.api.PostStatus;
import wordpresshx.api.PostType;
import wordpresshx.api.Posts;
import wordpresshx.api.SortOrder;
import wordpresshx.api.Term;
import wordpresshx.api._internal.TypedReads;
import wordpresshx.api._php.Native;

/** A post that passed the checks of `PhpTypedReads.row`, with its properties for the values read later. */
typedef PostRow = {
	final id:Int;
	final status:PostStatus;
	final fields:NativeAssocArray<NativeValue>;
}

/*
	This is not a doc comment, which Haxe would copy into every plugin that
	reads posts.

	`Posts.find`, `Posts.list` and `Terms.forPost` on PHP: `get_post`,
	`new WP_Query`, `get_metadata_raw` and `get_the_terms`, with every value
	narrowed (see `NativeValue`) before it becomes a typed value.

	A published post of a type with `hiddenFromVisitors` is for its author
	and for who may `edit_post` it (`mayReadHidden`): `read_post` would give it to everybody. Only a
	plugin that has such a type is compiled with these checks (`hidden`).

	A post is kept only when it is a `WP_Post` with an `ID` from 1 to
	2147483647, the expected post type, a status in `PostStatus`, and, for a
	status other than `publish`, `current_user_can('read_post', id)`. A list
	runs one WP_Query with the arguments that `args` builds; when the total is
	asked for and a page past the first finds no post, WordPress counts no
	posts either, so a second query counts the matching posts without the
	page, as the core REST API's posts controller does.

	Nothing is read while the post type, or the taxonomy of a term filter, is
	not registered: before `init` registers the plugin's, `get_permalink`
	would give a post's link as a blog post's and `read_post` would report
	`_doing_it_wrong()`, and WP_Query would match no term. `find` then gives
	null and a list the empty one. A visitor's list of another status than
	`publish` is empty without a query too, and of several statuses the visitor gets `publish`: WP_Query's `perm` would count the
	posts that have no author (user 0) in `found_posts`, and core REST
	refuses such a list to a visitor. `terms` gives null while the taxonomy
	is not registered.

	Only `TypedReads`, which the checked expansions call, reaches these
	functions.

	A meta value is the stored value without the registered default
	(`get_metadata_raw`, whose `get_post_metadata` filter still runs), read
	with the rules of the generated sanitize callbacks: a `String` field
	takes a string; an `Int` field an int, or its canonical decimal text,
	from -2147483648 to 2147483647; a `Bool` field `true`, `'1'` or `1`, and
	`false`, `''`, `'0'` or `0`; a closed set exactly the word of one of its
	constants (`TypedReads.choice`). Every other value, and none, reads as the
	field's default.
 */
@:allow(wordpresshx.api._internal.TypedReads)
@:allow(wordpresshx.api._internal.TypedWrites)
final class PhpTypedReads {
	static inline final INT_MAX = 2147483647;

	/* A get_edit_post_link filter can ask for the very link it is computing. */
	static final editing:Array<Int> = [];

	/*
		Check the live ID, status and type before passing that same post to
		WordPress. Core checks edit_post and the registration, and "raw"
		leaves the ampersand for esc_url where markup writes the link.
	 */
	static function editUrl(id:Int, postType:String):String {
		if (editing.contains(id)) {
			return "";
		}
		final post = Std.downcast(Native.get_post(id), WpPost);
		final current = known(post, [postType]);
		if (current == null || current.id != id) {
			return "";
		}
		editing.push(id);
		try {
			final url = PhpPosts.text(Native.get_edit_post_link(post, "raw"));
			editing.pop();
			return url;
		} catch (error:php.Throwable) {
			editing.pop();
			throw error;
		}
	}

	static function find<T>(id:Int, postType:String, meta:Int->T):Null<PostOf<T>> {
		return Native.post_type_exists(postType) ? typed(Native.get_post(id), postType, meta) : null;
	}

	static function list<T>(query:ReadQuery, meta:Int->T):Array<PostOf<T>> {
		final statuses = readableStatuses(query);
		return statuses.length == 0 ? [] : typedPosts(fetchReadable(query, statuses, false, false), query, meta);
	}

	static function listWithTotal<T>(query:ReadQuery, meta:Int->T):PostList<PostOf<T>> {
		final statuses = readableStatuses(query);
		if (statuses.length == 0) {
			return {posts: [], total: 0, pages: 0};
		}
		final fields = fetchReadable(query, statuses, true, false);
		return counted(query, statuses, fields, typedPosts(fields, query, meta));
	}

	static function findCore(id:Int, postType:PostType):Null<Post> {
		final post = PhpPosts.read(Native.get_post(id));
		return post != null && post.type == postType ? post : null;
	}

	static function listCore(query:ReadQuery):Array<Post> {
		final statuses = readableStatuses(query);
		return statuses.length == 0 ? [] : corePosts(fetchReadable(query, statuses, false, false), query);
	}

	static function listCoreWithTotal(query:ReadQuery):PostList<Post> {
		final statuses = readableStatuses(query);
		if (statuses.length == 0) {
			return {posts: [], total: 0, pages: 0};
		}
		final fields = fetchReadable(query, statuses, true, false);
		return counted(query, statuses, fields, corePosts(fields, query));
	}

	static function typedPosts<T>(fields:NativeAssocArray<NativeValue>, query:ReadQuery, meta:Int->T):Array<PostOf<T>> {
		final posts:Array<PostOf<T>> = [];
		final asked = statuses(query);
		for (value in values(fields)) {
			final post = row(value, [query.postType]);
			// A `pre_get_posts` action can change the status.
			if (post != null && asked.contains(post.status)) {
				posts.push(record(post, meta));
			}
		}
		return posts;
	}

	static function corePosts(fields:NativeAssocArray<NativeValue>, query:ReadQuery):Array<Post> {
		final posts:Array<Post> = [];
		final asked = statuses(query);
		for (value in values(fields)) {
			final post = PhpPosts.read(value);
			if (post != null && post.type.toString() == query.postType && asked.contains(post.status)) {
				posts.push(post);
			}
		}
		return posts;
	}

	/* The post with this ID, whoever may read it. */
	static function findUnchecked<P>(id:Int, postType:String, read:PostRow->P):Null<P> {
		final post = Native.post_type_exists(postType) ? known(Native.get_post(id), [postType]) : null;
		return post == null ? null : read(post);
	}

	/*
		The oldest post of any status in `PostStatus` with this slug or meta
		value. WP_Query gets the statuses by name: its `any` leaves out those
		that a plugin excludes from searches.

		The value is looked up as WordPress stores it, after `sanitize_title`
		or the field's sanitize callback. A text that is empty then finds
		nothing: it is no key, and the first post without one would be another
		post. The post itself must have the value too, since a
		`pre_get_posts` action can take the condition out of the query.

		An unchecked search suppresses the filters that a plugin uses to hide
		posts from the current user or language.
	 */
	static function findBy<P>(key:PostKey, postType:String, read:PostRow->P, checked:Bool):Null<P> {
		if (!Native.post_type_exists(postType)) {
			return null;
		}
		final slug = key.slug == null ? "" : PhpPosts.text(Native.sanitize_title(key.slug));
		final meta = key.meta;
		final values:Array<String> = [];
		if (meta != null) {
			for (value in meta.values) {
				final stored = scalar(Native.sanitize_meta(meta.key, value, "post", postType));
				if (stored != null) {
					values.push(stored);
				}
			}
		}
		// A post without a value reads as the field's default, so a default tells no post from another: it is no key either,
		// also when the sanitize callback made it of another value.
		if (slug == ""
			&& (meta == null
				|| meta.orMissing
				|| values.length == 0
				|| (values.length == 1 && values[0] == "")
				|| (key.fallback != null && values.contains(key.fallback)))) {
			return null;
		}
		final args = new NativeAssocArray<QueryArg>();
		args["post_type"] = Native.textArg(postType);
		args["post_status"] = Native.listArg(items([
			for (status in [
				PostStatus.Publish,
				PostStatus.Future,
				PostStatus.Draft,
				PostStatus.Pending,
				PostStatus.Private
			])
				Native.textArg(status.toString())
		]));
		args["posts_per_page"] = Native.intArg(Posts.MAX_PER_PAGE);
		final orderBy = new NativeAssocArray<QueryArg>();
		orderBy["ID"] = Native.textArg("ASC");
		args["orderby"] = Native.mapArg(orderBy);
		args["ignore_sticky_posts"] = Native.boolArg(true);
		args["no_found_rows"] = Native.boolArg(true);
		args["suppress_filters"] = Native.boolArg(!checked);
		if (meta == null) {
			// Not `name`, with which WP_Query looks for one page of the site.
			args["post_name__in"] = Native.listArg(items([Native.textArg(slug)]));
		} else {
			args["meta_query"] = Native.listArg(items([Native.mapArg(stores(meta.key, values, "IN"))]));
		}
		final posts = PhpPosts.field(Native.queryFields(new WpQuery(args)), "posts");
		if (posts != null && Native.is_array(posts)) {
			for (value in Native.array_values(posts)) {
				final post = checked ? row(value, [postType]) : known(value, [postType]);
				if (post != null
					&& (meta == null ? PhpPosts.text(PhpPosts.field(post.fields,
						"post_name")) == slug : values.indexOf(scalar(Native.get_metadata_raw("post", post.id, meta.key, true))) >= 0)) {
					return read(post);
				}
			}
		}
		return null;
	}

	/*
		A list as `list` gives it, of posts of any status, whoever may read them. Its query asks for no `perm`, and
		suppresses the filters that a plugin uses to hide posts from the current user or language.
	 */
	static function listUnchecked<P>(query:ReadQuery, read:PostRow->P):Array<P> {
		final posts:Array<P> = [];
		final statuses = statuses(query);
		if (!registered(query) || statuses.length == 0) {
			return posts;
		}
		final args = args(query, statuses, false, false);
		args["perm"] = Native.textArg("");
		args["suppress_filters"] = Native.boolArg(true);
		for (value in values(fetch(args))) {
			final post = known(value, [query.postType]);
			// A `pre_get_posts` action can change the status, and code that deletes drafts must not get a public post.
			if (post != null && statuses.contains(post.status)) {
				posts.push(read(post));
			}
		}
		return posts;
	}

	/* How a post of one of the plugin's types is read, whoever may read it. */
	static function typedPost<T>(meta:Int->T):PostRow->PostOf<T> {
		return post -> record(post, meta);
	}

	/* How a post or page of WordPress is read, whoever may read it. */
	static function corePost(post:PostRow):Post {
		final type = PhpPosts.text(PhpPosts.field(post.fields, "post_type")) == "page" ? PostType.Page : PostType.Post;
		return PhpPosts.record(post.id, type, post.status, post.fields);
	}

	/* A string, an int or a bool as the text that the database holds for it; null for any other value. */
	static function scalar(value:Null<NativeValue>):Null<String> {
		return value != null && (Native.is_string(value) || Native.is_int(value) || Native.is_bool(value)) ? Native.strval(value) : null;
	}

	static function terms(taxonomy:String, postTypes:Array<String>, id:Int):Null<Array<Term>> {
		if (!Native.taxonomy_exists(taxonomy) || row(Native.get_post(id), postTypes) == null) {
			return null;
		}
		final found = Native.get_the_terms(id, taxonomy);
		if (Native.is_wp_error(found)) {
			return null;
		}
		final terms:Array<Term> = [];
		// `false` is WordPress's answer for a post without terms; any other value that is not an array reads as none too.
		if (!Native.is_array(found)) {
			return terms;
		}
		for (value in Native.array_values(found)) {
			final term = readTerm(value);
			if (term != null) {
				terms.push(term);
			}
		}
		return terms;
	}

	static function text(postId:Int, key:String, fallback:String):String {
		final value = Native.get_metadata_raw("post", postId, key, true);
		return Native.is_string(value) ? Native.strval(value) : fallback;
	}

	static function number(postId:Int, key:String, fallback:Int):Int {
		final value = Native.get_metadata_raw("post", postId, key, true);
		final known = if (Native.is_int(value)) {
			Native.intval(value);
		} else if (Native.is_string(value)) {
			// Canonical decimal text only, as the generated sanitize callback accepts it: `(string) (int) $value === $value`.
			final converted = Native.intval(value);
			Std.string(converted) == Native.strval(value) ? converted : null;
		} else {
			null;
		};
		return known != null && known >= -INT_MAX - 1 && known <= INT_MAX ? known : fallback;
	}

	static function flag(postId:Int, key:String, fallback:Bool):Bool {
		final value = Native.get_metadata_raw("post", postId, key, true);
		if (Native.is_bool(value)) {
			return Native.boolValue(value);
		}
		if (Native.is_int(value)) {
			final number = Native.intval(value);
			return number == 1 ? true : number == 0 ? false : fallback;
		}
		if (Native.is_string(value)) {
			return switch Native.strval(value) {
				case "1": true;
				case "" | "0": false;
				case _: fallback;
			};
		}
		return fallback;
	}

	/*
		The arguments of the WP_Query of `query` for posts of these statuses, in the order the CLI README
		lists them. Only a list `withTotal` makes WordPress count all the
		matching posts, which is a query more. With `counting`, the arguments
		that count them for a page past the last one: no `paged`, only ids,
		one post per page, and no caches to fill, as
		`WP_REST_Posts_Controller::get_items` counts them.
	 */
	static function args(query:ReadQuery, statuses:Array<PostStatus>, withTotal:Bool, counting:Bool):NativeAssocArray<QueryArg> {
		final ids = givenPosts(query);
		final order = (query.order == null ? SortOrder.Desc : query.order).toString();
		final orderBy = new NativeAssocArray<QueryArg>();
		orderBy[(query.orderBy == null ? PostOrderBy.Date : query.orderBy).toString()] = Native.textArg(order);
		// The id breaks ties in the same direction, so that pages neither repeat nor skip a post.
		orderBy["ID"] = Native.textArg(order);
		final args = new NativeAssocArray<QueryArg>();
		args["post_type"] = Native.textArg(query.postType);
		args["post_status"] = statuses.length == 1 ? Native.textArg(statuses[0].toString()) : Native.listArg(items([for (status in statuses) Native.textArg(status.toString())]));
		if (query.all) {
			args["posts_per_page"] = Native.intArg(-1);
			// A `pre_get_posts` action that sets a page size for this post type would otherwise cut the list.
			args["nopaging"] = Native.boolArg(true);
		} else {
			args["posts_per_page"] = Native.intArg(counting ? 1 : TypedReads.perPage(query.perPage));
			if (!counting) {
				args["paged"] = Native.intArg(TypedReads.page(query.page));
			}
		}
		args["orderby"] = ids != null && query.orderBy == null ? Native.textArg("post__in") : Native.mapArg(orderBy);
		args["ignore_sticky_posts"] = Native.boolArg(true);
		args["no_found_rows"] = Native.boolArg(!withTotal);
		args["suppress_filters"] = Native.boolArg(false);
		// The database returns only the posts the user may read, so a page holds them. For several statuses, `fetchReadable` sees to it.
		if (statuses.length == 1 && (statuses[0] != Publish || hidden(query.postType))) {
			args["perm"] = Native.textArg(statuses[0] == Private ? "readable" : "editable");
		}
		if (ids != null) {
			args["post__in"] = idsArg(ids);
		} else if (query.exclude != null && query.exclude.length > 0) {
			args["post__not_in"] = idsArg(query.exclude);
		}
		if (query.search != null) {
			args["s"] = Native.textArg(query.search);
		}
		if (query.author != null) {
			args["author"] = Native.intArg(query.author);
		}
		if (query.parent != null) {
			args["post_parent"] = Native.intArg(query.parent);
		}
		final term = query.term;
		if (term != null && hasTerm(query)) {
			final clause = new NativeAssocArray<QueryArg>();
			clause["taxonomy"] = Native.textArg(query.taxonomy);
			clause["field"] = Native.textArg("slug");
			clause["terms"] = Native.listArg(items([Native.textArg(term)]));
			args["tax_query"] = Native.listArg(items([Native.mapArg(clause)]));
		}
		final meta = query.meta;
		if (meta != null) {
			final others = meta.others;
			final values = others == null ? stores(meta.key, meta.values, "IN") : stores(meta.key, others, "NOT IN");
			if (meta.orMissing) {
				final missing = new NativeAssocArray<QueryArg>();
				missing["key"] = Native.textArg(meta.key);
				missing["compare"] = Native.textArg("NOT EXISTS");
				final either = new NativeAssocArray<QueryArg>();
				either["relation"] = Native.textArg("OR");
				either["0"] = Native.mapArg(values);
				either["1"] = Native.mapArg(missing);
				args["meta_query"] = Native.mapArg(either);
			} else {
				args["meta_query"] = Native.listArg(items([Native.mapArg(values)]));
			}
		}
		if (counting) {
			args["fields"] = Native.textArg("ids");
			args["update_post_meta_cache"] = Native.boolArg(false);
			args["update_post_term_cache"] = Native.boolArg(false);
		}
		return args;
	}

	/* The clause of a `meta_query` for the posts that store one of `values` under `key`, or with `NOT IN` none of them. */
	static inline function stores(key:String, values:Array<String>, compare:String):NativeAssocArray<QueryArg> {
		final clause = new NativeAssocArray<QueryArg>();
		clause["key"] = Native.textArg(key);
		clause["value"] = Native.listArg(items([for (value in values) Native.textArg(value)]));
		// IN keeps each value as it is: WordPress trims a value compared with `=`. BINARY compares
		// bytes, as Haxe compares strings, not in the collation's case-insensitive order.
		clause["compare"] = Native.textArg(compare);
		clause["type"] = Native.textArg("BINARY");
		return clause;
	}

	/*
		Whether a post can match: the post type and the taxonomy of the term filter are registered, the author and the parent
		can be one, and a list of `ids` has one. WP_Query takes the author 0 and an empty `post__in` for no filter.
	 */
	static function registered(query:ReadQuery):Bool {
		final ids = givenPosts(query);
		return (ids == null || ids.length > 0)
			&& (query.author == null || query.author > 0)
			&& (query.parent == null || query.parent >= 0)
			&& Native.post_type_exists(query.postType)
			&& (!hasTerm(query) || Native.taxonomy_exists(query.taxonomy));
	}

	/* The IDs of `ids` without those of `exclude`, or null for a list without `ids`. WP_Query ignores `post__not_in` beside `post__in`. */
	static function givenPosts(query:ReadQuery):Null<Array<Int>> {
		final exclude = query.exclude;
		return query.ids == null || exclude == null || exclude.length == 0 ? query.ids : query.ids.filter(id -> !exclude.contains(id));
	}

	static function idsArg(ids:Array<Int>):QueryArg {
		return Native.listArg(items([for (id in ids) Native.intArg(id)]));
	}

	/* The statuses that the list asks for. */
	static function statuses(query:ReadQuery):Array<PostStatus> {
		return query.status == null ? [PostStatus.Publish] : query.status;
	}

	/* The same without those of which a visitor can read no post; none when no post can match. A checked list without one runs no query. */
	static function readableStatuses(query:ReadQuery):Array<PostStatus> {
		return registered(query) ? statuses(query).filter(status -> (status == PostStatus.Publish && !hidden(query.postType))
			|| Native.get_current_user_id() != 0) : [];
	}

	/*
		The properties of the WP_Query of a list for the current user, after it ran.

		WP_Query has one `perm` for all statuses, so for several of them this adds a condition: a status whose posts the user
		may read from everybody, or the user's own posts of another one that the list asks for. It names every status, so that
		a `pre_get_posts` action that asks for more adds nothing to the total. Such an action can also suppress the filters.
		Then the condition was not asked, the result can count posts that the user may not read, and this gives no property:
		no posts, and the total 0. `statuses` are those of `readableStatuses`.
	 */
	static function fetchReadable(query:ReadQuery, statuses:Array<PostStatus>, withTotal:Bool, counting:Bool):NativeAssocArray<NativeValue> {
		final args = args(query, statuses, withTotal, counting);
		if (statuses.length < 2) {
			return fetch(args);
		}
		final open:Array<String> = [];
		final own:Array<String> = [];
		for (status in statuses) {
			final everybody = (status == Publish && !hidden(query.postType))
				|| typeAllows(query.postType, status == Private ? "read_private_posts" : "edit_others_posts");
			(everybody ? open : own).push(status.toString());
		}
		final global:NativeValue = SuperGlobal.GLOBALS["wpdb"];
		final database = Std.downcast(global, WpDatabase);
		final table = database == null ? "" : PhpPosts.text(database.posts);
		final among = (names:Array<String>) -> '$table.post_status IN (\'${names.join("', '")}\')';
		final allowed = open.length == 0 ? [] : [among(open)];
		if (own.length > 0) {
			allowed.push('($table.post_author = ${Native.get_current_user_id()} AND ${among(own)})');
		}
		final condition = ' AND (${allowed.join(" OR ")})';
		final found = new WpQuery(new NativeAssocArray<QueryArg>());
		var added = false;
		// Another query can run inside this one, such as that of a `pre_get_posts` action.
		final limit = (where:NativeValue, asked:NativeValue) -> {
			if (asked != found) {
				return where;
			}
			added = true;
			return Native.filteredText(PhpPosts.text(where) + condition);
		};
		Native.addWhereFilter("posts_where", limit, php.Const.PHP_INT_MAX, 2);
		found.query(args);
		Native.removeWhereFilter("posts_where", limit, php.Const.PHP_INT_MAX);
		return added ? Native.queryFields(found) : new NativeAssocArray<NativeValue>();
	}

	/* Whether the current user has the capability that the post type names for `act`. */
	static function typeAllows(postType:String, act:String):Bool {
		final capability = typeCapability(postType, act);
		return capability != "" && Native.currentUserCanAll(capability);
	}

	/* The capability that the post type names for `act`, or `""`. */
	static function typeCapability(postType:String, act:String):String {
		final type = Std.downcast(Native.get_post_type_object(postType), WpPostType);
		return type == null ? "" : capabilityFor(Native.typeFields(type), act);
	}

	/* The capability that a post type or taxonomy names for `act` in its `cap`, or `""`. */
	static function capabilityFor(properties:NativeAssocArray<NativeValue>, act:String):String {
		final names = Std.downcast(PhpPosts.field(properties, "cap"), WpCapabilities);
		return names == null ? "" : PhpPosts.text(PhpPosts.field(Native.capabilityFields(names), act));
	}

	/* The properties of the `WP_Query` with these arguments, after it ran. */
	static function fetch(args:NativeAssocArray<QueryArg>):NativeAssocArray<NativeValue> {
		return Native.queryFields(new WpQuery(args));
	}

	/* What the query found; any other value than an array reads as nothing. */
	static function values(fields:NativeAssocArray<NativeValue>):NativeIndexedArray<NativeValue> {
		final posts = PhpPosts.field(fields, "posts");
		return posts != null && Native.is_array(posts) ? Native.array_values(posts) : new NativeIndexedArray<NativeValue>();
	}

	/*
		The page of `posts` with its totals. When a page past the first finds
		no post, WordPress does not count the matching posts (`WP_Query` skips
		`FOUND_ROWS` for an empty page), so a second query counts them, as
		the core REST API does.
	 */
	static function counted<P>(query:ReadQuery, statuses:Array<PostStatus>, fields:NativeAssocArray<NativeValue>, posts:Array<P>):PostList<P> {
		var total = count(PhpPosts.field(fields, "found_posts"));
		if (total < 1 && TypedReads.page(query.page) > 1) {
			total = count(PhpPosts.field(fetchReadable(query, statuses, true, true), "found_posts"));
		}
		return {
			posts: posts,
			total: total,
			pages: TypedReads.pages(total, query.all ? INT_MAX : usedPerPage(PhpPosts.field(fields, "query_vars"), TypedReads.perPage(query.perPage)))
		};
	}

	/* `posts_per_page` of the query's `query_vars`, an int from 1 to 2147483647, or `fallback`. */
	static function usedPerPage(queryVars:Null<NativeValue>, fallback:Int):Int {
		if (queryVars == null || !Native.is_array(queryVars)) {
			return fallback;
		}
		final value = PhpPosts.field(Native.arrayEntries(queryVars), "posts_per_page");
		if (value == null || !Native.is_int(value)) {
			return fallback;
		}
		final number = Native.intval(value);
		return number >= 1 && number <= INT_MAX ? number : fallback;
	}

	/* Whether the query filters by a term: a slug that is neither null nor empty, as `?topic=` or an "All" choice sends. */
	static function hasTerm(query:ReadQuery):Bool {
		return query.term != null && query.term.length > 0;
	}

	/* A number of posts: an int from 0 to 2147483647, or 0. */
	static function count(value:Null<NativeValue>):Int {
		if (value == null || !Native.is_int(value)) {
			return 0;
		}
		final number = Native.intval(value);
		return number >= 0 && number <= INT_MAX ? number : 0;
	}

	static function items(values:Array<QueryArg>):NativeIndexedArray<QueryArg> {
		final items = new NativeIndexedArray<QueryArg>();
		for (value in values) {
			items.push(value);
		}
		return items;
	}

	/* The post of `postType` that `value` holds, with its title, slug, link, date and meta, or null. */
	static function typed<T>(value:NativeValue, postType:String, meta:Int->T):Null<PostOf<T>> {
		final post = row(value, [postType]);
		return post == null ? null : record(post, meta);
	}

	/* The typed record of a post, with its title, slug, link, date and meta. */
	static function record<T>(post:PostRow, meta:Int->T):PostOf<T> {
		return {
			id: post.id,
			status: post.status,
			title: PhpPosts.text(PhpPosts.field(post.fields, "post_title")),
			slug: PhpPosts.text(PhpPosts.field(post.fields, "post_name")),
			link: PhpPosts.link(post.id),
			date: PhpPosts.date(post.status, post.fields),
			authorId: PhpPosts.whole(PhpPosts.field(post.fields, "post_author")),
			parentId: PhpPosts.whole(PhpPosts.field(post.fields, "post_parent")),
			menuOrder: PhpPosts.whole(PhpPosts.field(post.fields, "menu_order")),
			modified: PhpPosts.modified(post.fields),
			meta: meta(post.id)
		};
	}

	/*
		Whether `postType` is one of the plugin's with `hiddenFromVisitors`. wphx gives their names to the compile of a
		plugin that has one. For every other plugin this is `false` when it is compiled, and leaves nothing in the PHP.
	 */
	static inline function hidden(postType:String):Bool {
		#if wordpress_hx_hidden_post_types
		return haxe.macro.Compiler.getDefine("wordpress-hx-hidden-post-types").split(",").contains(postType);
		#else
		return false;
		#end
	}

	#if wordpress_hx_hidden_post_types
	/* Whether the user may read a published post of a hidden type: its author, or who may edit it. No visitor (user 0) is the author of a post without one. */
	static function mayReadHidden(post:PostRow):Bool {
		final user = Native.get_current_user_id();
		return user != 0
			&& (user == PhpPosts.whole(PhpPosts.field(post.fields, "post_author")) || Native.current_user_can("edit_post", post.id));
	}
	#end

	/* The post that `value` holds when it is one of `postTypes` that the user may read, or null. */
	static function row(value:NativeValue, postTypes:Array<String>):Null<PostRow> {
		final post = known(value, postTypes);
		#if wordpress_hx_hidden_post_types
		if (post != null
			&& post.status == Publish
			&& hidden(PhpPosts.text(PhpPosts.field(post.fields, "post_type")))
			&& !mayReadHidden(post)) {
			return null;
		}
		#end
		return post == null || (post.status != PostStatus.Publish && !Native.current_user_can("read_post", post.id)) ? null : post;
	}

	/* The post that `value` holds when it is one of `postTypes`, whoever may read it, or null. */
	static function known(value:NativeValue, postTypes:Array<String>):Null<PostRow> {
		final post = Std.downcast(value, WpPost);
		if (post == null) {
			return null;
		}
		final fields = Native.get_object_vars(post);
		final rawId = PhpPosts.field(fields, "ID");
		if (rawId == null || !Native.is_int(rawId)) {
			return null;
		}
		final id = Native.intval(rawId);
		final status = PhpPosts.postStatus(PhpPosts.field(fields, "post_status"));
		if (id < 1 || id > INT_MAX || status == null || postTypes.indexOf(PhpPosts.text(PhpPosts.field(fields, "post_type"))) < 0) {
			return null;
		}
		return {id: id, status: status, fields: fields};
	}

	/* The term that `value` holds, or null: a `WP_Term` with a `term_id` from 1 to 2147483647. */
	static function readTerm(value:NativeValue):Null<Term> {
		final term = Std.downcast(value, WpTerm);
		if (term == null) {
			return null;
		}
		final fields = Native.termFields(term);
		final rawId = PhpPosts.field(fields, "term_id");
		if (rawId == null || !Native.is_int(rawId)) {
			return null;
		}
		final id = Native.intval(rawId);
		if (id < 1 || id > INT_MAX) {
			return null;
		}
		final rawParent = PhpPosts.field(fields, "parent");
		final parent = rawParent != null && Native.is_int(rawParent) ? Native.intval(rawParent) : 0;
		return {
			id: id,
			name: PhpPosts.text(PhpPosts.field(fields, "name")),
			slug: PhpPosts.text(PhpPosts.field(fields, "slug")),
			parentId: parent >= 0 && parent <= INT_MAX ? parent : 0};
	}
}
#end
