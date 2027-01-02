package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import sys.io.File;
import wordpress.hx.build._internal.ClosedSet;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec;

/** The post type that a read names. */
enum ReadType {
	/** `Post` or `Page`: core's post type of this name, `post` or `page`. */
	CoreType(name:String);

	/** A `Post` record, which is a post or a page. */
	CoreRecord;

	/**
		A post type class of the plugin, with its post type name and its post
		meta. The name is empty where this compile does not know it yet: a
		compile that types the read before `WordPress.plugin` checks the
		declaration after typing, and only the private compile writes PHP.
		The meta is null for a class that cannot be a post type class, read
		before the declaration: the check after typing then reports it, as
		not declared or by the declaration's own error.
	**/
	PluginType(reference:Ref<ClassType>, className:String, name:String, meta:Null<Array<PluginPostMeta>>);
}

/** What a post type reference names as it is written (`TypedReadMacros.writtenPostType`). */
enum WrittenPostType {
	/** `Post` or `Page`: core's post type of this name, `post` or `page`. */
	CorePostTypeName(name:String);

	/** A class, which `postTypes` of `WordPress.plugin` must declare. */
	PostTypeClass(reference:Ref<ClassType>);
}

/** One entry of `with`: a constructor of `PostPart`, with the size of a `FeaturedImage`. */
private typedef ReadPart = {
	final name:String;
	final size:Null<Expr>;
}

/** What a read gives: one post or null, an array of posts, or a `PostList`. */
private enum ReadResult {
	OnePost;
	SomePosts;
	CountedPosts;
}

/** The post types and taxonomies a compile knows: those `WordPress.plugin` collected, or those of the plan in the private compile. */
private typedef ContentView = {
	final postTypes:Array<PostTypeLine>;
	final taxonomies:Array<TaxonomyLine>;

	/** Whether the names come from the plan, which then must agree with the source. */
	final planned:Bool;
}

/** A taxonomy that a read names, resolved: its class, as written, and its name (empty where the compile does not know it yet). */
private typedef ReadTaxonomy = {
	final className:String;
	final written:String;
	final name:String;
}

/**
	The compile-time half of the reads of `Posts` and of `Terms.forPost`:
	each names a post type class or `Post`/`Page`, and a taxonomy class,
	which these functions check and resolve into the names that
	WordPress stores, then expand to a call of `TypedReads` with them.

	A post type class gives its post meta here as `PostTypes.of` derives it
	(`WordPress.postMetaFields`): field, meta key, type and default. Its
	post type name and a taxonomy's name and post types come from the
	declarations: in the typing compile from `WordPress.plugin`, which may be
	typed after the read, so a check that needs it runs after typing; in the
	private compile, which writes the PHP and does not type the declaration,
	from the plan (`wordpress-hx-planned-content`), whose meta keys must be
	the ones the class gives.
**/
@:access(wordpresshx.WordPress)
@:access(wordpresshx._internal.TypedWriteMacros)
final class TypedReadMacros {
	/** What a read can name where the plugin has no such post type class. */
	static inline final CORE_CLASSES = "`Post` or `Page`";

	/** The checks of reads typed before `WordPress.plugin` in this compile, run after typing. */
	static var deferred:Array<ContentView->Void> = [];

	/** The post type classes with `hiddenFromVisitors`, whose posts have no `link` to read. */
	static final hiddenPostTypes:Array<String> = [];

	static var checksRegistered = false;

	/** The plan's post types and taxonomies, read once per compile. */
	static var plannedView:Null<ContentView> = null;

	/** The names of the post types whose reader this compile has (`sharedReader`). */
	static var sharedReaders:Array<String> = [];

	/** The option that does what an argument of `WP_Query` or `get_posts` does. By its letters, `include` would be `exclude`. */
	static final WP_QUERY_OPTIONS = [
		"include" => "ids",
		"post__in" => "ids",
		"post__not_in" => "exclude",
		"post_status" => "status",
		"post_parent" => "parent",
		"posts_per_page" => "perPage",
		"numberposts" => "perPage",
		"paged" => "page",
		"s" => "search"
	];

	/** The options of `Posts.list`. */
	static final LIST_OPTIONS = [
		"status",
		"perPage",
		"page",
		"orderBy",
		"order",
		"ids",
		"exclude",
		"search",
		"author",
		"parent",
		"term",
		"meta",
		"with"
	];

	/** The constructors of `PostPart`, and the type that each adds to a post. */
	static final PARTS:Map<String, ComplexType> = [
		"Author" => macro :wordpresshx.api.WithAuthor,
		"RenderedExcerpt" => macro :wordpresshx.api.WithRenderedExcerpt,
		"FeaturedImage" => macro :wordpresshx.api.WithFeaturedImage
	];

	/** The parts as an author writes them. */
	static final PART_FORMS = ["Author", "RenderedExcerpt", "FeaturedImage(Medium)"];

	/** The fields of a `Post`, and those of a `PostOf<T>`, which a read `with` parts copies. */
	static final CORE_FIELDS = [
		"id",
		"type",
		"status",
		"title",
		"slug",
		"link",
		"date",
		"authorId",
		"parentId",
		"menuOrder",
		"modified"
	];

	static final OWN_FIELDS = CORE_FIELDS.filter(field -> field != "type").concat(["meta"]);

	/** The type of each option of `Posts.list` that every post type takes. */
	static final OPTION_TYPES:Map<String, ComplexType> = [
		"status" => macro :Null<wordpresshx.api.PostStatus>,
		"perPage" => macro :Null<Int>,
		"page" => macro :Null<Int>,
		"orderBy" => macro :Null<wordpresshx.api.PostOrderBy>,
		"order" => macro :Null<wordpresshx.api.SortOrder>,
		"search" => macro :Null<String>,
		"author" => macro :Int,
		"parent" => macro :Int,
		"ids" => macro :Array<Int>,
		"exclude" => macro :Array<Int>
	];

	static inline final ANY_POST_TYPE = "a post type class of the plugin, `Post` or `Page`";
	static inline final TERM_EXAMPLE = "term: {taxonomy: Topic, slug: \"news\"}";

	public static function find(postType:Null<Expr>, key:Null<Expr>, options:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = shownName("find", checked);
		if (quiet()) {
			final reference = displayedReference(postType);
			final parts = displayedParts(displayedWith(options));
			final record = withTypes(reference.record, parts.names);
			return placeholder([reference.statement, displayedKey(reference.owner, key), parts.statement], macro :Null<$record>);
		}
		WordPress.refuseEmptyCall(name, [postType, key], name + "(Task, id)");
		requireArgument(postType, "`" + name + "` is called without a post type", name + "(Task, id)", position);
		requireArgument(key, "`" + name + "` is called without an id", name + "(" + ExprTools.toString(postType) + ", id)", position);
		final written = WordPress.unwrapped(key);
		final fields = switch written.expr {
			case EObjectDecl(fields): fields;
			case EBlock([]): [];
			case _: null;
		};
		switch written.expr {
			case EConst(CString(_, _)):
				PluginErrors.FindKeyForm.fail("`" + name + "` is given a text, not an id", "{slug: " + ExprTools.toString(written) + "}", key.pos);
			case _:
		}
		// The author's expression is evaluated outside the call, which alone may use the private functions of TypedReads.
		final value = fields == null ? macro @:pos(key.pos) ($key : Int) : null;
		final type = readType(postType, "`" + name + "` post type");
		final given = readOptions(name, name + "(" + ExprTools.toString(postType) + ", id, {with: [Author]})", ["with"], options);
		final parts = given.length == 0 ? [] : readParts(name, given[0].expr, type);
		if (fields != null) {
			return withParts(findBy(name, fields, key.pos, type, postType.pos, checked), type, parts, OnePost, position);
		}
		final call = switch type {
			case CoreType(coreName):
				final coreType = coreConstant(coreName, position);
				checked ? macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.findCore(wphxReadId,
					$coreType) : macro @:pos(position) @:privateAccess
				wordpresshx.api._internal.TypedReads.findCoreUnchecked(wphxReadId, $coreType);
			case CoreRecord:
				macro null;
			case PluginType(reference, _, typeName, meta):
				final reader = metaReader(reference, meta, postType.pos);
				checked ? macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.find(wphxReadId, $v{typeName},
					$reader) : macro @:pos(position) @:privateAccess
				wordpresshx.api._internal.TypedReads.findUnchecked(wphxReadId, $v{typeName}, $reader);
		};
		return withParts(macro @:pos(position) {
			final wphxReadId = $value;
			$call;
		}, type, parts, OnePost, position);
	}

	/** `Posts.find` by `{slug: value}` or `{meta: {field: value}}`. */
	static function findBy(name:String, fields:Array<ObjectField>, at:Position, type:ReadType, typePosition:Position, checked:Bool):Expr {
		final example = switch type {
			case PluginType(_, _, _, meta) if (meta != null && meta.length > 0): "{meta: {" + meta[0].field
					+ ": "
					+ exampleValue(meta[0], type)
					+ "}}";
			case _: "{slug: \"about\"}";
		};
		if (fields.length != 1 || (fields[0].field != "slug" && fields[0].field != "meta")) {
			final given = fields.length == 0 ? " is given no key" : " is given `" + [for (field in fields) field.field].join("` and `") + "`, not one key";
			PluginErrors.FindKeyForm.fail("`" + name + "`" + given + " to find a post by", example, at);
		}
		final value = fields[0].expr;
		if (WordPress.isNullLiteral(value)) {
			PluginErrors.FindKeyForm.fail("`" + name + "` is given no `" + fields[0].field + "`", example, value.pos);
		}
		final slug = fields[0].field == "slug" ? macro @:pos(value.pos) ($value : Null<String>) : macro null;
		final meta = fields[0].field == "meta" ? metaFilter(name, value, type) : macro null;
		final fallback:Null<String> = fields[0].field == "meta" ? storedFallback(value, type) : null;
		final call = switch type {
			case CoreType(coreName):
				final coreType = coreConstant(coreName, at);
				macro @:pos(at) @:privateAccess wordpresshx.api._internal.TypedReads.findCoreBy(wphxReadKey, $coreType, $v{checked});
			case CoreRecord:
				macro null;
			case PluginType(reference, _, typeName, known):
				final reader = metaReader(reference, known, typePosition);
				macro @:pos(at) @:privateAccess wordpresshx.api._internal.TypedReads.findBy(wphxReadKey, $v{typeName}, $reader, $v{checked});
		};
		return macro @:pos(at) {
			final wphxReadKey:wordpresshx.api._internal.TypedReads.PostKey = {slug: $slug, meta: $meta, fallback: $v{fallback}};
			$call;
		};
	}

	/** The default of the one field that `filter` names, as WordPress stores it. */
	static function storedFallback(filter:Expr, type:ReadType):Null<String> {
		return switch [WordPress.unwrapped(filter).expr, type] {
			case [EObjectDecl([{field: name}]), PluginType(_, _, _, meta)] if (meta != null):
				final field = Lambda.find(meta, known -> known.field == name);
				field == null ? null : switch field.kind {
					case StringMeta(fallback) | ChoiceMeta(fallback, _): fallback;
					case IntMeta(fallback): Std.string(fallback);
					case BoolMeta(fallback): fallback ? "1" : "0";
				};
			case _: null;
		};
	}

	/** `Posts.get(id)`, which `Posts.find` replaces. */
	public static function removedGet(arguments:Array<Expr>):Expr {
		final id = arguments.length == 0 ? "id" : ExprTools.toString(arguments[0]);
		return PluginErrors.RemovedRead.fail("`Posts.get` is gone", "`Posts.find(Post, " + id + ")`, or `Posts.find(Page, " + id + ")` for a page",
			Context.currentPos());
	}

	/** `Posts.query(query)`, which `Posts.list` replaces; the fix has the options as they are written there. */
	public static function removedQuery(arguments:Array<Expr>):Expr {
		var type:Null<String> = "Post";
		var given = "";
		final options:Array<String> = [];
		switch arguments.length == 0 ? null : WordPress.unwrapped(arguments[0]).expr {
			case EObjectDecl(fields):
				for (field in fields) {
					final value = ExprTools.toString(field.expr);
					switch field.field {
						case "type":
							type = switch value {
								case "Post" | "PostType.Post": "Post";
								case "Page" | "PostType.Page": "Page";
								case _: null;
							};
							given = value;
						case "limit":
							options.push("perPage: " + value);
						case name:
							options.push(name + ": " + value);
					}
				}
			case _ if (arguments.length > 0):
				return PluginErrors.RemovedRead.fail("`Posts.query` is gone",
					"`Posts.list(Post, {perPage: 5})`, or `Posts.list(Page, ...)` for pages, with the options of `" + ExprTools.toString(arguments[0]) +
					"` in the call; `limit` is `perPage`",
					Context.currentPos());
			case _:
		}
		final rest = (options.length == 0 ? "" : ", {" + options.join(", ") + "}") + ")`";
		return PluginErrors.RemovedRead.fail("`Posts.query` is gone",
			type == null ? "`Posts.list(Post"
			+ rest
			+ " or `Posts.list(Page"
			+ rest
			+ ", whichever `"
			+ given
			+ "` says, such as in a `switch`" : "`Posts.list(" + type + rest,
			Context.currentPos());
	}

	static function shownName(act:String, checked:Bool):String {
		return "Posts." + act + (checked ? "" : "WithoutPermissionCheck");
	}

	/** Keep the declared type with the ID. A core Post carries its own choice of post or page. */
	public static function editUrl(post:Null<Expr>):Expr {
		if (quiet()) {
			return placeholder([post], macro :String);
		}
		final target = TypedWriteMacros.writtenPost("Posts.editUrl", post, "Posts.editUrl(task)", Context.currentPos());
		final value = target.stored;
		final type = switch target.type {
			case PluginType(_, _, name, _) | CoreType(name): macro $v{name};
			case CoreRecord: macro switch wphxReadPost.type {
					case Post: "post";
					case Page: "page";
					case _: "";
				};
		};
		return macro @:pos(post.pos) {
			final wphxReadPost = $value;
			wphxReadPost == null ? "" : @:privateAccess wordpresshx.api._internal.TypedReads.editUrl(wphxReadPost.id, $type);
		};
	}

	/** `Posts.storedContent`, checked or not, and `Posts.renderedContent`, as `act` names them. */
	public static function content(act:String, post:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = shownName(act, checked);
		final stored = act == "storedContent";
		if (quiet()) {
			return placeholder([post], stored ? macro :Null<String> : macro :Null<wordpresshx.api.RenderedContent>);
		}
		final target = TypedWriteMacros.writtenPost(name, post, name + "(task)", position);
		final value = target.stored;
		final postTypes = switch target.type {
			case PluginType(_, _, postType, _): [postType];
			case CoreType(postType): [postType];
			case CoreRecord: ["post", "page"];
		};
		final call = stored ? macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.storedContent(wphxReadPost, $v{postTypes},
			$v{checked}) : macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.renderedContent(wphxReadPost, $v{postTypes});
		return macro @:pos(position) {
			final wphxReadPost = $value;
			$call;
		};
	}

	/** `Posts.list`, `Posts.listWithTotal`, and with `all` `Posts.listAll`, which has no pages. */
	public static function list(postType:Null<Expr>, options:Null<Expr>, checked:Bool, withTotal = false, all = false):Expr {
		final position = Context.currentPos();
		final name = shownName(all ? "listAll" : withTotal ? "listWithTotal" : "list", checked);
		if (quiet()) {
			return displayedList(postType, options, withTotal);
		}
		// Without a check, every status can come back, so the author names the one that they want.
		final example = checked ? all ? "{orderBy: Title}" : "{perPage: 20}" : "{status: Draft}";
		WordPress.refuseEmptyCall(name, [postType, options], name + "(Task, " + example + ")");
		requireArgument(postType, "`" + name + "` is called without a post type", name + "(Task, " + example + ")", position);
		final given = readOptions(name, name + "(Task, " + example + ")", LIST_OPTIONS, options);
		if (!checked) {
			final status = Lambda.find(given, option -> option.field == "status");
			requireArgument(status == null || WordPress.isNullLiteral(status.expr) ? null : status.expr, "`"
				+ name
				+ "` is called without a `status`",
				name
				+ "("
				+ ExprTools.toString(postType)
				+ ", "
				+ example
				+ ")", position);
		}
		final written = (option:String) -> Lambda.exists(given, field -> field.field == option && !WordPress.isNullLiteral(field.expr));
		for (option in given) {
			if (all && (option.field == "perPage" || option.field == "page")) {
				PluginErrors.PageOfAll.fail("`" + name + "` sets `" + option.field + "`, but it gives every post", option.field, shownName("list", checked),
					option.expr.pos);
			}
			if (option.field == "order" && written("order") && written("ids") && !written("orderBy")) {
				PluginErrors.OrderOfIds.fail("`" + name + "` sets `order` for a list of `ids`, which keeps the order of the IDs", option.expr.pos);
			}
		}
		final type = readType(postType, "`" + name + "` post type");
		// The options in the order they are written, which is the order Haxe evaluates the record's fields in.
		final fields:Array<ObjectField> = [{field: "postType", expr: macro $v{postTypeName(type)}}];
		var taxonomy = "";
		var parts:Array<ReadPart> = [];
		for (option in given) {
			final value = option.expr;
			switch option.field {
				case "term":
					final term = termFilter(name, value, type);
					taxonomy = term.taxonomy;
					fields.push({field: "term", expr: term.slug});
				case "meta":
					fields.push({field: "meta", expr: metaFilter(name, value, type)});
				case "with":
					parts = readParts(name, value, type);
				case "author" | "parent":
					if (option.field == "parent") {
						requireParents(name, type, value.pos);
					}
					// A null one, such as a query value that a visitor left out, would be no filter, and the list would hold the
					// posts of everybody. The argument of `givenId` is no `Null<Int>`, so Haxe's null safety refuses a value that can
					// be null, unless the code tested it. wphx knows that error by the name of the function (`CompilerOutput.nullFix`).
					fields.push({field: option.field, expr: macro @:pos(value.pos) wordpresshx.api._internal.TypedReads.givenId($value)});
				case "ids" | "exclude":
					// As for an author: a null list would be no filter.
					fields.push({field: option.field, expr: macro @:pos(value.pos) wordpresshx.api._internal.TypedReads.givenIds($value)});
				case "status":
					final several = isStatusList(value);
					final one = macro @:pos(value.pos) wordpresshx.api._internal.TypedReads.oneStatus(($value : Null<wordpresshx.api.PostStatus>));
					fields.push({field: "status", expr: several ? macro @:pos(value.pos) ($value : Null<Array<wordpresshx.api.PostStatus>>) : one});
				case option:
					final optionType = OPTION_TYPES.get(option);
					fields.push({field: option, expr: macro @:pos(value.pos) ($value : $optionType)});
			}
		}
		for (option in LIST_OPTIONS) {
			if (option != "with" && !Lambda.exists(fields, field -> field.field == option)) {
				fields.push({field: option, expr: macro null});
			}
		}
		fields.push({field: "taxonomy", expr: macro $v{taxonomy}});
		// The IDs are the author's own number of posts, so the usual page of 10 would cut them without a word.
		final every = all || (written("ids") && !written("perPage") && !written("page"));
		fields.push({field: "all", expr: macro $v{every}});
		final query = {expr: EObjectDecl(fields), pos: position};
		final act = checked ? withTotal ? "WithTotal" : "" : "Unchecked";
		final call = switch type {
			case CoreType(_) | CoreRecord:
				final read = "listCore" + act;
				macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.$read(wphxReadQuery);
			case PluginType(reference, _, _, meta):
				final reader = metaReader(reference, meta, postType.pos);
				final read = "list" + act;
				macro @:pos(position) @:privateAccess wordpresshx.api._internal.TypedReads.$read(wphxReadQuery, $reader);
		};
		final read = macro @:pos(position) {
			final wphxReadQuery:wordpresshx.api._internal.TypedReads.ReadQuery = $query;
			$call;
		};
		return withParts(read, type, parts, withTotal ? CountedPosts : SomePosts, position);
	}

	/** Whether the `status` of a list is a list of statuses, such as `[Draft, Pending]`, and not one. */
	static function isStatusList(status:Expr):Bool {
		if (WordPress.unwrapped(status).expr.match(EArrayDecl(_))) {
			return true;
		}
		final types = (expected:Expr) -> try {
			Context.typeExpr(expected);
			true;
		} catch (error:haxe.macro.Expr.Error) {
			false;
		};
		return !types(macro @:pos(status.pos) ($status : Null<wordpresshx.api.PostStatus>))
			&& types(macro @:pos(status.pos) ($status : Null<Array<wordpresshx.api.PostStatus>>));
	}

	/** Refuses the `parent` filter of a list of posts that have none. */
	static function requireParents(name:String, type:ReadType, position:Position):Void {
		final refuse = subject -> PluginErrors.ParentNotHierarchical.report("`" + name + "` sets `parent`, but " + subject + " is not hierarchical", position);
		if (type.match(CoreType("post"))) {
			refuse("the post type `Post`");
		}
		TypedWriteMacros.requireFeature(type, postType -> postType.hierarchical, className -> refuse("the post type `" + className + "`"));
	}

	/** The parts that `with` lists, each once. They change the type of the result, so the list must be written in the call. */
	static function readParts(name:String, parts:Expr, type:ReadType):Array<ReadPart> {
		if (WordPress.isNullLiteral(parts)) {
			return [];
		}
		final found:Array<ReadPart> = [];
		final items = switch WordPress.unwrapped(parts).expr {
			case EArrayDecl([{expr: EFor(_, _) | EWhile(_, _, _)}]): null;
			case EArrayDecl(items): items;
			case _: null;
		};
		if (items == null) {
			return PluginErrors.PartsNotListed.fail("`" + name + "` `with` is `" + PluginError.quote(ExprTools.toString(parts)) + "`, not an array literal",
				parts.pos);
		}
		for (item in items) {
			final part = readPart(item);
			if (part == null) {
				final written = PluginError.quote(ExprTools.toString(item));
				final given = ~/\(.*$/s.replace(written, "");
				final choice = given == "FeaturedImage" ? "`FeaturedImage(Medium)`, or another size" : PluginError.nameChoice(given, PART_FORMS);
				PluginErrors.UnknownPart.fail("`"
					+ name
					+ "` `with` lists `"
					+ written
					+ "`, "
					+ (given == "FeaturedImage" ? "without one size" : "which is no part of a post"),
					written, choice, item.pos);
				continue;
			}
			if (Lambda.exists(found, other -> other.name == part.name)) {
				PluginErrors.PartTwice.fail("`" + name + "` `with` lists `" + part.name + "` twice", part.name, item.pos);
			}
			if (part.name == "FeaturedImage") {
				TypedWriteMacros.requireFeature(type, postType -> postType.supports.contains(SupportsThumbnail),
					className -> PluginErrors.ImageNotSupported.report("`" + name + "` asks for the featured image, but the post type `" + className
						+ "` has none", WordPress.simpleName(className),
						item.pos));
			}
			found.push(part);
		}
		return found;
	}

	/** One entry of `with`: `Author`, `PostPart.Author` or `FeaturedImage(size)`; null for any other expression. */
	static function readPart(item:Expr):Null<ReadPart> {
		final call = switch WordPress.unwrapped(item).expr {
			case ECall(constructor, [size]): {constructor: constructor, size: size};
			case ECall(_, _): return null;
			case _: {constructor: item, size: null};
		};
		final name = switch WordPress.unwrapped(call.constructor).expr {
			case EConst(CIdent(name)): name;
			case EField({expr: EConst(CIdent("PostPart")) | EField(_, "PostPart")}, name): name;
			case _: return null;
		};
		return PARTS.exists(name) && (call.size != null) == (name == "FeaturedImage") ? {name: name, size: call.size} : null;
	}

	/** The type of a post `with` these parts: `PostOf<Task> & WithAuthor`. */
	static function withTypes(record:ComplexType, parts:Array<String>):ComplexType {
		return parts.length == 0 ? record : TIntersection([record].concat([for (part in parts) PARTS[part]]));
	}

	/**
		A read whose posts have the parts: each post is a new record of its
		fields and the parts, whose names and types the compiler checks. For
		several posts, the users and the images are read into WordPress's cache
		first, so that their number does not change the number of queries.
	**/
	static function withParts(read:Expr, type:ReadType, parts:Array<ReadPart>, result:ReadResult, position:Position):Expr {
		if (parts.length == 0) {
			return read;
		}
		final record = switch type {
			case PluginType(reference, _, _, _):
				final ownerType = Context.toComplexType(TInst(reference, []));
				macro :wordpresshx.api.PostOf<$ownerType>;
			case CoreType(_) | CoreRecord: macro :wordpresshx.api.Post;
		};
		final names = type.match(PluginType(_, _, _, _)) ? OWN_FIELDS : CORE_FIELDS;
		final extended = withTypes(record, [for (part in parts) part.name]);
		final fields:Array<ObjectField> = [
			for (name in names)
				{field: name, expr: macro @:pos(position) wphxReadPost.$name}
		];
		final before:Array<Expr> = [];
		final loads:Array<Expr> = [];
		// WordPress reads the author of each post whose excerpt it renders.
		if (Lambda.exists(parts, part -> part.name == "Author" || part.name == "RenderedExcerpt")) {
			loads.push(macro @:pos(position) @:privateAccess
				wordpresshx.api._internal.PostParts.loadAuthors([for (wphxReadPost in wphxReadPosts) wphxReadPost.authorId]));
		}
		for (part in parts) {
			switch part.name {
				case "Author":
					fields.push({
						field: "author",
						expr: macro @:pos(position) @:privateAccess wordpresshx.api._internal.PostParts.author(wphxReadPost.authorId)
					});
				case "RenderedExcerpt":
					fields.push({
						field: "renderedExcerpt",
						expr: macro @:pos(position) @:privateAccess wordpresshx.api._internal.PostParts.renderedExcerpt(wphxReadPost.id)
					});
				case _:
					final size = part.size;
					before.push(macro @:pos(size.pos) final wphxReadSize:wordpresshx.api.ImageSize = $size);
					fields.push({
						field: "featuredImage",
						expr: macro @:pos(position) @:privateAccess wordpresshx.api._internal.PostParts.featuredImage(wphxReadPost.id, wphxReadSize)
					});
					loads.push(macro @:pos(position) @:privateAccess
						wordpresshx.api._internal.PostParts.loadImages([for (wphxReadPost in wphxReadPosts) wphxReadPost.id]));
			}
		}
		final post = {expr: EObjectDecl(fields), pos: position};
		final posts = macro @:pos(position) ([for (wphxReadPost in wphxReadPosts) $post] : Array<$extended>);
		final statements = before.concat(switch result {
			case OnePost: [macro @:pos(position) final wphxReadPost = $read, macro @:pos(position) (wphxReadPost == null ? null : $post : Null<$extended>)];
			case SomePosts: [macro @:pos(position) final wphxReadPosts = $read].concat(loads).concat([posts]);
			case CountedPosts: [macro @:pos(position) final wphxReadFound = $read, macro @:pos(position) final wphxReadPosts = wphxReadFound.posts].concat(loads)
					.concat([
						macro @:pos(position) ({
							posts: $posts,
							total: wphxReadFound.total,
							pages: wphxReadFound.pages
						} : wordpresshx.api.PostList<$extended>)
					]);
		});
		return {expr: EBlock(statements), pos: position};
	}

	public static function termsForPost(taxonomy:Null<Expr>, post:Null<Expr>):Expr {
		final position = Context.currentPos();
		if (quiet()) {
			return placeholder([displayedTaxonomy(taxonomy), post], macro :Null<Array<wordpresshx.api.Term>>);
		}
		WordPress.refuseEmptyCall("Terms.forPost", [taxonomy, post], "Terms.forPost(Topic, post)");
		requireArgument(taxonomy, "`Terms.forPost` is called without a taxonomy", "Terms.forPost(Topic, post)", position);
		requireArgument(post, "`Terms.forPost` is called without a post", "Terms.forPost(" + ExprTools.toString(taxonomy) + ", post)", position);
		if (coreTaxonomy(post) != null) {
			PluginErrors.TermsPostNotRead.fail("`Terms.forPost` post `" + ExprTools.toString(post) + "` is a taxonomy, which comes first", post.pos);
		}
		final typedPost = Context.typeExpr(post);
		final type = recordType(typedPost.t, post);
		final resolved = readTaxonomy(taxonomy, "`Terms.forPost` taxonomy", type, "`Terms.forPost` reads");
		final postTypes = switch type {
			case CoreType(name): [name];
			case CoreRecord: attachedCoreTypes(resolved);
			case PluginType(_, _, name, _): [name];
		};
		final stored = Context.storeTypedExpr(typedPost);
		return macro @:pos(position) {
			final wphxReadPost = $stored;
			@:privateAccess wordpresshx.api._internal.TypedReads.terms($v{resolved.name}, $v{postTypes}, wphxReadPost);
		};
	}

	/**
		Whether this compile only answers an editor (a display request) or
		builds the browser script, where a read neither checks nor resolves:
		the arguments are typed for the editor's answers, and the read has
		its type and throws, as the API does on every target but PHP.
	**/
	static function quiet():Bool {
		return WordPress.isDisplayRequest() || WordPress.isEditorCompile();
	}

	/** Each written argument typed as a statement, then a throw with the read's type. */
	static function placeholder(arguments:Array<Null<Expr>>, result:ComplexType):Expr {
		final statements = [
			for (argument in arguments)
				if (argument != null && !WordPress.isNullLiteral(argument)) argument
		];
		statements.push(unavailable(result));
		return macro $b{statements};
	}

	static function unavailable(result:ComplexType):Expr {
		return macro(@:privateAccess wordpresshx.api._internal.TypedReads.unavailable("wordpresshx.api has only a PHP backend") : $result);
	}

	/**
		The post type that a read names, without checking it: the record the
		read returns (`PostOf<C>` for a class `C`, else `Post`), and the
		reference typed as a statement, so that the editor can answer about
		it, with the class. A display request or the browser script's compile
		types the code around the read with them.
	**/
	static function displayedReference(postType:Null<Expr>):{record:ComplexType, statement:Null<Expr>, owner:Null<Ref<ClassType>>} {
		if (postType == null || WordPress.isNullLiteral(postType)) {
			return {record: macro :wordpresshx.api.Post, statement: null, owner: null};
		}
		final core = macro @:pos(postType.pos) ($postType : wordpresshx.CorePostType);
		final asCore = try Context.typeExpr(core) catch (error:haxe.macro.Expr.Error) null;
		final coreName = asCore == null ? null : WordPress.constantString(asCore);
		if (coreName == "post" || coreName == "page") {
			return {record: macro :wordpresshx.api.Post, statement: core, owner: null};
		}
		final reference = try Context.typeExpr(postType) catch (error:haxe.macro.Expr.Error) null;
		return switch reference == null ? null : WordPress.unwrap(reference).expr {
			case TTypeExpr(TClassDecl(owner)):
				final ownerType = Context.toComplexType(TInst(owner, []));
				{record: macro :wordpresshx.api.PostOf<$ownerType>, statement: postType, owner: owner};
			case _:
				{record: macro :wordpresshx.api.Post, statement: postType, owner: null};
		};
	}

	/** `meta` of a read or write that is not checked: each constant of a closed set typed as one, so that `{shelf: Fiction}` names it. */
	static function displayedMeta(owner:Null<Ref<ClassType>>, meta:Expr):Expr {
		return switch meta.expr {
			case EObjectDecl(fields) if (owner != null):
				{
					expr: EObjectDecl([
						for (field in fields) {
							final set = ClosedSet.ofField(owner.get(), field.field);
							final value = field.expr;
							final type = set == null ? null : ClosedSet.complexType(set);
							{field: field.field, expr: type == null ? value : macro @:pos(value.pos) ($value : Null<$type>), quotes: field.quotes};
						}
					]),
					pos: meta.pos
				};
			case _: meta;
		};
	}

	/** What `Posts.find` finds by, with the `meta` in it as `displayedMeta` gives it. */
	static function displayedKey(owner:Null<Ref<ClassType>>, key:Null<Expr>):Null<Expr> {
		return switch key == null ? null : key.expr {
			case EObjectDecl([{field: "meta", expr: meta}]):
				{expr: EObjectDecl([{field: "meta", expr: displayedMeta(owner, meta)}]), pos: key.pos};
			case _: key;
		};
	}

	/** A taxonomy reference that types: `Category` and `Tag` need the type that names them, unless a class has the name. */
	static function displayedTaxonomy(taxonomy:Null<Expr>):Null<Expr> {
		final asClass = taxonomy == null ? null : try Context.typeExpr(taxonomy) catch (error:haxe.macro.Expr.Error) null;
		return taxonomy == null
			|| asClass != null
			|| coreTaxonomy(taxonomy) == null ? taxonomy : macro @:pos(taxonomy.pos) ($taxonomy : wordpresshx.CoreTaxonomy);
	}

	/** `term` or `terms`, with each `taxonomy` as `displayedTaxonomy` gives it; the items of a list each on its own, since two taxonomies have two types. */
	static function displayedTerms(terms:Expr):Expr {
		return switch terms.expr {
			case EArrayDecl(items):
				macro @:pos(terms.pos) $b{[for (item in items) displayedTerms(item)]};
			case EObjectDecl(fields):
				{
					expr: EObjectDecl([
						for (field in fields)
							field.field == "taxonomy" ? {field: field.field, expr: displayedTaxonomy(field.expr), quotes: field.quotes} : field
					]),
					pos: terms.pos
				};
			case _: terms;
		};
	}

	/** The value of `with` in the options of a read that only an editor asks about. */
	static function displayedWith(options:Null<Expr>):Null<Expr> {
		return switch options == null ? null : WordPress.unwrapped(options).expr {
			case EObjectDecl(fields):
				final parts = Lambda.find(fields, field -> field.field == "with");
				parts == null ? null : parts.expr;
			case _: options;
		};
	}

	/** The parts that `with` names so far, and the list typed as a statement, so that the editor completes its entries. */
	static function displayedParts(parts:Null<Expr>):{names:Array<String>, statement:Null<Expr>} {
		final items = switch parts == null ? null : WordPress.unwrapped(parts).expr {
			case EArrayDecl(items): items;
			case _: [];
		};
		final names:Array<String> = [];
		for (item in items) {
			final part = readPart(item);
			if (part != null && !names.contains(part.name)) {
				names.push(part.name);
			}
		}
		return {names: names, statement: parts == null ? null : macro @:pos(parts.pos) ($parts : Array<wordpresshx.api.PostPart>)};
	}

	/** `Posts.list`, `Posts.listAll` or `Posts.listWithTotal` in a display request: the options typed with their types, then null with the result's type. */
	static function displayedList(postType:Null<Expr>, options:Null<Expr>, withTotal:Bool):Expr {
		final statements:Array<Expr> = [];
		final reference = displayedReference(postType);
		if (reference.statement != null) {
			statements.push(reference.statement);
		}
		final parts = displayedParts(options == null
			|| !WordPress.unwrapped(options).expr.match(EObjectDecl(_)) ? null : displayedWith(options));
		if (parts.statement != null) {
			statements.push(parts.statement);
		}
		final record = withTypes(reference.record, parts.names);
		final result = withTotal ? macro :wordpresshx.api.PostList<$record> : macro :Array<$record>;
		switch options == null ? null : WordPress.unwrapped(options).expr {
			case EObjectDecl(fields):
				final common:Array<ObjectField> = [];
				for (field in fields) {
					if (field.field == "status" && isStatusList(field.expr)) {
						statements.push(macro @:pos(field.expr.pos) (${field.expr} : Null<Array<wordpresshx.api.PostStatus>>));
					} else if (OPTION_TYPES.exists(field.field)) {
						common.push(field);
					} else if (field.field != "with") {
						statements.push(switch field.field {
							case "term": displayedTerms(field.expr);
							case "meta": displayedMeta(reference.owner, field.expr);
							case _: field.expr;
						});
					}
				}
				final record = {expr: EObjectDecl(common), pos: options.pos};
				statements.push(macro final options:wordpresshx.api.PostListOptions = $record);
			case _:
				if (options != null && !WordPress.isNullLiteral(options)) {
					statements.push(options);
				}
		}
		statements.push(unavailable(result));
		return macro $b{statements};
	}

	static function requireArgument(argument:Null<Expr>, problem:String, example:String, position:Position):Void {
		if (WordPress.isOmitted(argument)) {
			PluginErrors.DeclarationWithoutArguments.fail(problem, example, position);
		}
	}

	/** `PostType.Post` or `PostType.Page` for core's post type `name`. */
	static function coreConstant(name:String, position:Position):Expr {
		return name == "page" ? macro @:pos(position) wordpresshx.api.PostType.Page : macro @:pos(position) wordpresshx.api.PostType.Post;
	}

	static function postTypeName(type:ReadType):String {
		return switch type {
			case CoreType(name): name;
			case CoreRecord: "post";
			case PluginType(_, _, name, _): name;
		};
	}

	/**
		The post type that `expression` names: `Post` or `Page`, or a post
		type class that `postTypes` of `WordPress.plugin` declares, written
		directly, as `PostTypes.saved` takes it.
	**/
	static function readType(expression:Expr, subject:String):ReadType {
		return switch writtenPostType(expression, subject) {
			case CorePostTypeName(name): CoreType(name);
			case PostTypeClass(reference): pluginType(reference, PluginError.quote(ExprTools.toString(expression)), subject, expression.pos);
		};
	}

	/**
		What a post type reference names as it is written: `Post` or `Page`,
		core's post type of that name, or a class, which the caller checks
		against `postTypes`. A string, a conversion or any other expression is
		the error `WPHX7981`. `PostTypes.listUrl` and `PostTypes.newUrl` take
		their post type the same way (`AdminUrlMacros`).
	**/
	public static function writtenPostType(expression:Expr, subject:String):WrittenPostType {
		final written = PluginError.quote(ExprTools.toString(expression));
		final castAt = WordPress.castPosition(expression);
		if (castAt != null) {
			PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` converts a value, which could name any post type", ANY_POST_TYPE, castAt);
		}
		switch WordPress.unwrapped(expression).expr {
			case EConst(CString(value, _)) if (value == "post" || value == "page"):
				PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` names core's post type by string",
					"`" + WordPress.upperFirst(value) + "`", expression.pos);
			case EConst(CString(_, _)):
				PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` names a post type by string", ANY_POST_TYPE, expression.pos);
			case _:
		}
		// `Post` and `Page` first, as for `PostTypes.saved`: with `CorePostType` expected, Haxe reads them as its values.
		final asCore = try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpresshx.CorePostType));
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final core = asCore == null ? null : WordPress.constantString(asCore);
		if (core == "post" || core == "page") {
			return CorePostTypeName(core);
		}
		final asClass = try {
			Context.typeExpr(expression);
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		return switch asClass == null ? null : WordPress.unwrap(asClass).expr {
			case TTypeExpr(TClassDecl(reference)):
				PostTypeClass(reference);
			case _:
				PluginErrors.PostTypeReferenceForm.fail(subject + " `" + written + "` is not a post type class of the plugin, `Post` or `Page`",
					ANY_POST_TYPE, expression.pos);
		};
	}

	/**
		A post type class, with its post meta as `PostTypes.of` derives it and
		its post type name when the compile knows the declarations, which are
		checked now or after typing. `otherwise` is what the error for an
		undeclared class offers to name instead.
	**/
	static function pluginType(reference:Ref<ClassType>, written:String, subject:String, position:Position, otherwise = CORE_CLASSES):ReadType {
		final owner = reference.get();
		final className = owner.pack.concat([owner.name]).join(".");
		final known = view(position);
		if (known == null) {
			// The declaration is checked after typing; until then the class is read only for its fields'
			// types, so that a class that no declaration could name is refused as one that is not declared.
			defer(later -> {
				requirePostType(later, className, written, subject, position, otherwise);
			});
			return PluginType(reference, className, "", fieldTypes(owner));
		}
		final declared = requirePostType(known, className, written, subject, position, otherwise);
		final slug = WordPress.requiredDefine("wordpress-hx-project-id", position);
		final meta = [for (field in WordPress.postMetaFields(owner, className, slug)) field.value];
		if (known.planned) {
			checkPlannedKeys(declared, meta, className, position);
		}
		return PluginType(reference, className, declared.name, meta);
	}

	/**
		The post meta of a class that the compile cannot check against its
		declaration yet, for the expansion's types only: each field with the
		type of its value and an empty key and default, which only the private
		compile, which knows the declaration, writes into PHP. Null for a
		class that is not a final `@:structInit` class of `String`, `Int`,
		`Bool` and closed set fields: no post type class has that shape, and the check after
		typing reports it, as not declared, or with the error that its
		declaration gives.
	**/
	static function fieldTypes(owner:ClassType):Null<Array<PluginPostMeta>> {
		if (owner.isExtern
			|| owner.isInterface
			|| !owner.isFinal
			|| !owner.meta.has(":structInit")
			|| owner.statics.get().length > 0) {
			return null;
		}
		final meta:Array<PluginPostMeta> = [];
		for (field in owner.fields.get()) {
			final kind = switch [field.kind, Context.follow(field.type)] {
				case [FVar(_, _), TInst(_.get() => {pack: [], name: "String"}, [])]: StringMeta("");
				case [FVar(_, _), TAbstract(_.get() => {pack: [], name: "Int"}, [])]: IntMeta(0);
				case [FVar(_, _), TAbstract(_.get() => {pack: [], name: "Bool"}, [])]: BoolMeta(false);
				case [FVar(_, _), _] if (ClosedSet.of(field.type) != null):
					final set = ClosedSet.of(field.type);
					WordPress.requirePublicSet(set, "Post meta field `" + owner.name + "." + field.name + "`");
					final words = [for (constant in ClosedSet.constants(set)) constant.word ?? ""];
					ChoiceMeta(words.length == 0 ? "" : words[0], words);
				case _: return null;
			};
			meta.push({
				field: field.name,
				key: "",
				namedKey: false,
				label: "",
				kind: kind,
				sanitize: null,
				capability: null,
				location: null
			});
		}
		return meta;
	}

	static function requirePostType(known:ContentView, className:String, written:String, subject:String, position:Position, otherwise:String):PostTypeLine {
		final declared = Lambda.find(known.postTypes, postType -> postType.className == className);
		if (declared != null) {
			return declared;
		}
		if (known.planned) {
			PluginErrors.PlanDiffers.fail("The plugin plan has no post type `" + className + "`, which " + subject + " `" + written + "` reads", position);
		}
		return unknownPostType(className, written, subject, position, otherwise);
	}

	static function unknownPostType<T>(className:String, written:String, subject:String, position:Position, otherwise = CORE_CLASSES):T {
		return PluginErrors.UnknownPostTypeReference.fail(subject
			+ " `"
			+ written
			+ "` names the class `"
			+ className
			+ "`, which `postTypes` of `WordPress.plugin` does not declare as a post type",
			WordPress.simpleName(className), otherwise, position);
	}

	/**
		The meta fields the plan records for a post type, with their keys,
		types and defaults, must be those its class gives: the registration
		uses the plan's, and the read the class's.
	**/
	static function checkPlannedKeys(planned:PostTypeLine, meta:Array<PluginPostMeta>, className:String, position:Position):Void {
		final declared = [for (field in meta) field.field];
		final recorded = [for (key in planned.keys) key.field];
		if (declared.join(",") != recorded.join(",")) {
			PluginErrors.PlanDiffers.fail("The plugin plan lists the post meta fields `" + PluginError.quote(recorded.join(", ")) + "` of `" + className
				+ "`, but the class declares `" + PluginError.quote(declared.join(", ")) + "`",
				position);
		}
		for (index in 0...meta.length) {
			final kind = PluginPlanCodec.metaKind(meta[index].kind);
			if (planned.keys[index].kind != kind) {
				PluginErrors.PlanDiffers.fail("The plugin plan has the type and default `"
					+ PluginError.quote(planned.keys[index].kind)
					+ "` for `"
					+ className
					+ "."
					+ meta[index].field
						+ "`, but the class gives `"
						+ PluginError.quote(kind)
						+ "`",
					position);
			}
			if (planned.keys[index].key != meta[index].key) {
				PluginErrors.PlanDiffers.fail("The plugin plan has the meta key `"
					+ PluginError.quote(planned.keys[index].key)
					+ "` for `"
					+ className
					+ "."
					+ meta[index].field + "`, but the class gives `" + meta[index].key + "`",
					position);
			}
		}
	}

	/**
		The post types and taxonomies this compile knows, or null while
		`WordPress.plugin` has not been typed yet. A PHP compile is the
		private compile, which reads them from the plan, except that of
		`wphx test --targets php`, which types the declaration.
	**/
	static function view(position:Position):Null<ContentView> {
		if (Context.defined("php") && !Context.defined("wordpress-hx-test-classes")) {
			return planned(position);
		}
		final plugin = WordPress.collected;
		return plugin == null ? null : collectedView(plugin);
	}

	static function collectedView(plugin:PluginPlan):ContentView {
		final text = PluginPlanCodec.contentText(plugin.postTypes, plugin.taxonomies);
		final lines = PluginPlanCodec.readContentText(text);
		if (lines == null) {
			return PluginErrors.WordPressHxDefect.fail("the post types and taxonomies of `WordPress.plugin` do not read back", Context.currentPos());
		}
		return {postTypes: lines.postTypes, taxonomies: lines.taxonomies, planned: false};
	}

	static function planned(position:Position):ContentView {
		final known = plannedView;
		if (known != null) {
			return known;
		}
		final path = WordPress.requiredDefine("wordpress-hx-planned-content", position);
		final lines = PluginPlanCodec.readContentText(File.getContent(path));
		if (lines == null) {
			return PluginErrors.WordPressHxDefect.fail("wphx cannot read the post types and taxonomies that it wrote for the plugin's reads", position);
		}
		final read:ContentView = {postTypes: lines.postTypes, taxonomies: lines.taxonomies, planned: true};
		plannedView = read;
		return read;
	}

	/** Run `check` after typing, with the declarations that `WordPress.plugin` collected by then. */
	static function defer(check:ContentView->Void):Void {
		deferred.push(check);
		if (checksRegistered) {
			return;
		}
		checksRegistered = true;
		Context.onAfterTyping(_ -> {
			final plugin = WordPress.collected;
			// A compile that types no plugin, such as the tests of `wphx test`, leaves the checks to the build's typing compile.
			if (plugin == null) {
				return;
			}
			final known = collectedView(plugin);
			for (check in deferred) {
				check(known);
			}
		});
	}

	/**
		Refuse, after typing, each read of the `link` of a post of
		`className`, a post type with `hiddenFromVisitors`: WordPress gives a
		URL that opens no page. A post that code holds under another type,
		such as a record with a `link` of its own, is not found.
	**/
	public static function refuseLinks(className:String):Void {
		hiddenPostTypes.push(className);
		if (hiddenPostTypes.length > 1) {
			return;
		}
		Context.onAfterTyping(types -> {
			for (type in types) {
				switch type {
					case TClassDecl(_.get() => owner) if (!owner.isExtern && owner.pack[0] != "wordpresshx"):
						final fields = owner.fields.get().concat(owner.statics.get());
						if (owner.constructor != null) {
							fields.push(owner.constructor.get());
						}
						for (field in fields) {
							final body = field.expr();
							if (body != null) {
								refuseLinksIn(body);
							}
						}
					case _:
				}
			}
		});
	}

	static function refuseLinksIn(expression:TypedExpr):Void {
		switch expression.expr {
			// `with` copies each field of the post that it read into a new record, under this name.
			case TField({expr: TLocal({name: "wphxReadPost"})}, _):
			case TField(post, FAnon(_.get() => {name: "link"})):
				switch TypedWriteMacros.recordOf(post.t) {
					case OwnPost(_.get() => owner):
						final className = owner.pack.concat([owner.name]).join(".");
						if (hiddenPostTypes.indexOf(className) >= 0) {
							PluginErrors.HiddenPostLink.fail("`link` is read from a post of `"
								+ className
								+ "`, which is `hiddenFromVisitors`, so the post has no page and its URL opens nothing for a visitor",
								"link", expression.pos);
						}
					case _:
				}
			case _:
		}
		TypedExprTools.iter(expression, refuseLinksIn);
	}

	/**
		The function that builds a post's meta, an instance of the post type
		class, from the post id. In the PHP of a plugin, every call shares one
		function for each post type: written into each call, it made a call
		longer with each field.
	**/
	static function metaReader(reference:Ref<ClassType>, meta:Null<Array<PluginPostMeta>>, position:Position):Expr {
		final ownerType = Context.toComplexType(TInst(reference, []));
		if (meta == null) {
			// A class that cannot be a post type class, whose check after typing fails the compile.
			return macro @:pos(position) (postId:Int) -> (throw new haxe.exceptions.NotImplementedException("not a post type class"):$ownerType);
		}
		final fields:Array<ObjectField> = [
			for (field in meta)
				{
					field: field.field,
					expr: switch field.kind {
						case StringMeta(fallback): macro wordpresshx.api._internal.TypedReads.text(postId, $v{field.key}, $v{fallback});
						case IntMeta(fallback): macro wordpresshx.api._internal.TypedReads.number(postId, $v{field.key}, $v{fallback});
						case BoolMeta(fallback): macro wordpresshx.api._internal.TypedReads.flag(postId, $v{field.key}, $v{fallback});
						case ChoiceMeta(fallback, _):
							final set = ClosedSet.ofField(reference.get(), field.field);
							macro wordpresshx.api._internal.TypedReads.choice(postId, $v{field.key}, ${ClosedSet.all(set, position)},
								${ClosedSet.constant(set, fallback, position)});
					}
				}
		];
		final record = {expr: EObjectDecl(fields), pos: position};
		final read = macro @:pos(position) @:privateAccess (postId:Int) -> ($record : $ownerType);
		final known = view(position);
		if (known == null || !known.planned) {
			return read;
		}
		final owner = reference.get();
		final className = owner.pack.concat([owner.name]).join(".");
		return sharedReader(Lambda.find(known.postTypes, postType -> postType.className == className).name, read, position);
	}

	/**
		The one place that holds `read` for a post type of the plan: a static
		variable of a class that the first call of this compile adds. The post
		type's name, which no other post type has, names the class. `read` is
		typed here, in the module of the call, so its names mean the same in
		the class. Haxe forgets `sharedReaders` after each compile, also in a
		compile server, and types the project's modules again, so the class is
		there once in each compile that has a call.
	**/
	static function sharedReader(postType:String, read:Expr, position:Position):Expr {
		final name = "PostMeta_" + postType;
		if (!sharedReaders.contains(postType)) {
			Context.defineType({
				pack: ["wordpresshx", "privateentry"],
				name: name,
				pos: position,
				kind: TDClass(null, [], false, true),
				fields: [
					{
						name: "read",
						access: [APublic, AStatic, AFinal],
						kind: FVar(null, Context.storeTypedExpr(Context.typeExpr(read))),
						pos: position
					}
				]
			});
			sharedReaders.push(postType);
		}
		return macro @:pos(position) wordpresshx.privateentry.$name.read;
	}

	/** The options of a read in the order they are written, each once; none when they are left out. */
	static function readOptions(name:String, example:String, known:Array<String>, options:Null<Expr>):Array<ObjectField> {
		final values:Array<ObjectField> = [];
		if (options == null || WordPress.isNullLiteral(options)) {
			return values;
		}
		switch WordPress.unwrapped(options).expr {
			case EObjectDecl(fields):
				for (field in fields) {
					if (known.indexOf(field.field) < 0) {
						final option = WP_QUERY_OPTIONS.get(field.field);
						PluginErrors.UnknownOption.fail("`" + name + "` has no option `" + field.field + "`",
							field.field, option != null && known.contains(option) ? "`" + option + "`" : PluginError.optionChoice(field.field, known, name),
							field.expr.pos);
					}
					if (Lambda.exists(values, value -> value.field == field.field)) {
						PluginErrors.OptionTwice.fail("`" + name + "` sets `" + field.field + "` twice", field.field, field.expr.pos);
					}
					values.push(field);
				}
			case _:
				PluginErrors.OptionsNotObject.fail("`" + name + "` options are `" + PluginError.quote(ExprTools.toString(options)) +
					"`, not an object literal", example, options.pos);
		}
		return values;
	}

	/** The taxonomy name and the slug of `term`: `{taxonomy: Topic, slug: value}`; an empty name and null without one. */
	static function termFilter(name:String, term:Null<Expr>, type:ReadType):{taxonomy:String, slug:Expr} {
		if (term == null || WordPress.isNullLiteral(term)) {
			return {taxonomy: "", slug: macro null};
		}
		final fields = switch WordPress.unwrapped(term).expr {
			case EObjectDecl(fields): fields;
			case _:
				PluginErrors.QueryFilterForm.fail("`" + name + "` `term` is `" + PluginError.quote(ExprTools.toString(term))
					+ "`, not an object literal with `taxonomy` and `slug`",
					"term", TERM_EXAMPLE, term.pos);
		};
		final names = [for (field in fields) field.field];
		if (names.length == 1 && names[0] == "taxonomy") {
			PluginErrors.TermFilterWithoutSlug.fail("`" + name + "` `term` has no `slug`", TERM_EXAMPLE, term.pos);
		}
		if (names.length != 2 || names.indexOf("taxonomy") < 0 || names.indexOf("slug") < 0) {
			final shown = names.length == 0 ? "no field" : "`" + names.join("`, `") + "`";
			PluginErrors.QueryFilterForm.fail("`" + name + "` `term` has " + shown + ", not `taxonomy` and `slug`", "term", TERM_EXAMPLE, term.pos);
		}
		final taxonomy = Lambda.find(fields, field -> field.field == "taxonomy").expr;
		final slug = Lambda.find(fields, field -> field.field == "slug").expr;
		final resolved = readTaxonomy(taxonomy, "`" + name + "` `term` taxonomy", type, "`" + name + "` reads");
		return {taxonomy: resolved.name, slug: macro @:pos(slug.pos) ($slug : Null<String>)};
	}

	/** A value of the field to show in a fix. */
	static function exampleValue(field:PluginPostMeta, type:ReadType):String {
		return switch field.kind {
			case StringMeta(_): "\"\"";
			case IntMeta(_): "0";
			case BoolMeta(_): "false";
			case ChoiceMeta(word, _):
				final set = switch type {
					case PluginType(owner, _, _, _): ClosedSet.ofField(owner.get(), field.field);
					case CoreType(_) | CoreRecord: null;
				};
				final constant = Lambda.find(ClosedSet.constants(set), constant -> constant.word == word);
				set.get().name + "." + constant.name;
		};
	}

	/**
		The filter of `meta`, `{field: value}` for one post meta field of the
		post type class, as a call of the `TypedReads` function of the field's
		type; null without one.
	**/
	static function metaFilter(name:String, filter:Null<Expr>, type:ReadType):Expr {
		if (filter == null || WordPress.isNullLiteral(filter)) {
			return macro null;
		}
		final meta = switch type {
			case CoreType(_) | CoreRecord: [];
			case PluginType(_, _, _, null):
				// A class that cannot be a post type class: the check after typing fails the compile, so only the values are typed.
				return macro {
					$filter;
					null;
				};
			case PluginType(_, _, _, meta): meta;
		};
		final shownType = switch type {
			case CoreType(name): "`" + WordPress.upperFirst(name) + "`";
			case CoreRecord: "`Post`";
			case PluginType(_, className, _, _): "the post type class `" + className + "`";
		};
		if (meta.length == 0) {
			PluginErrors.MetaFilterWithoutMeta.fail("`" + name + "` of " + shownType + " sets `meta`, but " + shownType + " has no post meta", filter.pos);
		}
		final example = "meta: {" + meta[0].field + ": " + exampleValue(meta[0], type) + "}";
		final fields = switch WordPress.unwrapped(filter).expr {
			case EObjectDecl(fields): fields;
			case _:
				PluginErrors.QueryFilterForm.fail("`" + name + "` `meta` is `" + PluginError.quote(ExprTools.toString(filter)) + "`, not an object literal",
					"meta", example, filter.pos);
		};
		for (field in fields) {
			if (!Lambda.exists(meta, known -> known.field == field.field)) {
				PluginErrors.MetaFilterUnknownField.fail("`" + name + "` `meta` names `" + field.field + "`, which " + shownType + " does not have",
					field.field, PluginError.nameChoice(field.field, [for (known in meta) known.field]), field.expr.pos);
			}
		}
		if (fields.length != 1) {
			final shown = fields.length == 0 ? "no field" : fields.length + " fields, `" + [for (field in fields) field.field].join("` and `") + "`";
			PluginErrors.MetaFilterFieldCount.fail("`" + name + "` `meta` names " + shown + ", and a query filters by one", example,
				fields.length == 0 ? filter.pos : fields[1].expr.pos);
		}
		final value = fields[0].expr;
		final field = Lambda.find(meta, known -> known.field == fields[0].field);
		return switch field.kind {
			case StringMeta(fallback):
				macro wordpresshx.api._internal.TypedReads.textMatch($v{field.key}, @:pos(value.pos) ($value : Null<String>), $v{fallback});
			case IntMeta(fallback):
				macro wordpresshx.api._internal.TypedReads.numberMatch($v{field.key}, @:pos(value.pos) ($value : Null<Int>), $v{fallback});
			case BoolMeta(fallback):
				macro wordpresshx.api._internal.TypedReads.flagMatch($v{field.key}, @:pos(value.pos) ($value : Null<Bool>), $v{fallback});
			case ChoiceMeta(fallback, _):
				final set = switch type {
					case PluginType(owner, _, _, _): ClosedSet.ofField(owner.get(), field.field);
					case CoreType(_) | CoreRecord: null;
				};
				final valueType = ClosedSet.complexType(set);
				macro wordpresshx.api._internal.TypedReads.choiceMatch($v{field.key}, @:pos(value.pos) ($value : Null<$valueType>), ${
					ClosedSet.all(set, value.pos)
				}, ${ClosedSet.constant(set, fallback, value.pos)});
		};
	}

	/**
		The taxonomy class `expression` names, which `taxonomies` of
		`WordPress.plugin` must declare and attach to the post type of `type`.
	**/
	static function readTaxonomy(expression:Expr, subject:String, type:ReadType, reader:String):ReadTaxonomy {
		final written = PluginError.quote(ExprTools.toString(expression));
		final anyTaxonomy = "a taxonomy class of the plugin" + (type.match(CoreRecord | CoreType("post")) ? ", `Category` or `Tag`" : "");
		final castAt = WordPress.castPosition(expression);
		if (castAt != null) {
			PluginErrors.TaxonomyReferenceForm.fail(subject + " `" + written + "` converts a value, which could name any taxonomy", anyTaxonomy, castAt);
		}
		switch WordPress.unwrapped(expression).expr {
			case EConst(CString(value = "category" | "post_tag", _)):
				PluginErrors.TaxonomyReferenceForm.fail(subject + " `" + written + "` names a taxonomy of WordPress by string",
					value == "category" ? "`Category`" : "`Tag`", expression.pos);
			case EConst(CString(_, _)):
				PluginErrors.TaxonomyReferenceForm.fail(subject + " `" + written + "` names a taxonomy by string", anyTaxonomy, expression.pos);
			case _:
		}
		final typed = try {
			Context.typeExpr(expression);
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final className = switch typed == null ? null : WordPress.unwrap(typed).expr {
			case TTypeExpr(TClassDecl(reference)): reference.get().pack.concat([reference.get().name]).join(".");
			case _:
				final core = coreTaxonomy(expression);
				if (core != null) {
					switch type {
						case CoreRecord | CoreType("post"):
						case CoreType(_) | PluginType(_, _, _, _):
							final owner = switch type {
								case PluginType(_, typeClass, _, _): WordPress.simpleName(typeClass);
								case _: "Page";
							};
							PluginErrors.CoreTaxonomyNotOnType.fail(subject + " `" + written + "` is a taxonomy of WordPress's posts, not of `" + owner
								+ "`, which " + reader, owner,
								expression.pos);
					}
					return {className: core, written: written, name: core};
				}
				PluginErrors.TaxonomyReferenceForm.fail(subject + " `" + written + "` is not " + anyTaxonomy, anyTaxonomy, expression.pos);
		};
		final position = expression.pos;
		final check = (known:ContentView) -> checkTaxonomy(known, className, written, subject, type, reader, position);
		final known = view(position);
		if (known == null) {
			defer(later -> {
				check(later);
			});
			return {className: className, written: written, name: ""};
		}
		return {className: className, written: written, name: check(known).name};
	}

	/** The name of WordPress's own taxonomy that `Category` or `Tag` names, or null for another expression. */
	static function coreTaxonomy(expression:Expr):Null<String> {
		final typed = try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpresshx.CoreTaxonomy));
		} catch (error:haxe.macro.Expr.Error) {
			null;
		};
		final name = typed == null ? null : WordPress.constantString(typed);
		return name == "category" || name == "post_tag" ? name : null;
	}

	/** The declared taxonomy of `className`, after checking that it is attached to the post type of `type`. */
	static function checkTaxonomy(known:ContentView, className:String, written:String, subject:String, type:ReadType, reader:String,
			position:Position):TaxonomyLine {
		final declared = Lambda.find(known.taxonomies, taxonomy -> taxonomy.className == className);
		final readShown = switch type {
			case CoreType(name): WordPress.upperFirst(name);
			case CoreRecord: "Post";
			case PluginType(_, typeClass, _, _): WordPress.simpleName(typeClass);
		};
		if (declared == null) {
			if (known.planned) {
				PluginErrors.PlanDiffers.fail("The plugin plan has no taxonomy `" + className + "`, which " + subject + " `" + written + "` reads", position);
			}
			PluginErrors.UnknownTaxonomyReference.fail(subject
				+ " `"
				+ written
				+ "` names the class `"
				+ className
				+ "`, which `taxonomies` of `WordPress.plugin` does not declare as a taxonomy",
				WordPress.simpleName(className), readShown, position);
		}
		final targets = switch type {
			case CoreRecord: ["post", "page"];
			case CoreType(name): [name];
			case PluginType(_, typeClass, _, _):
				final postType = Lambda.find(known.postTypes, postType -> postType.className == typeClass);
				// A post type that is not declared has been refused, or will be by its own check.
				postType == null ? [] : [postType.name];
		};
		if (targets.length > 0 && !Lambda.exists(targets, target -> declared.postTypes.indexOf(target) >= 0)) {
			// Each post type as the author names it: its class, or `Post` or `Page`.
			final shown = [
				for (name in declared.postTypes) {
					final postType = Lambda.find(known.postTypes, line -> line.name == name);
					postType == null ? WordPress.upperFirst(name) : WordPress.simpleName(postType.className);
				}
			];
			final attached = shown.length == 0 ? "no post type" : "`" + shown.join("`, `") + "`";
			final read = targets.length == 1 ? "`" + readShown + "`" : "`Post` or `Page`";
			PluginErrors.TaxonomyNotAttached.fail(subject + " `" + written + "` is attached to " + attached + ", not to " + read + ", which " + reader,
				readShown, WordPress.simpleName(className), position);
		}
		return declared;
	}

	/** The core post types of a `Post` record that `taxonomy` is attached to, `post`, `page` or both; empty where the compile does not know it yet. */
	static function attachedCoreTypes(taxonomy:ReadTaxonomy):Array<String> {
		if (taxonomy.className == "category" || taxonomy.className == "post_tag") {
			return ["post"];
		}
		final known = view(Context.currentPos());
		if (known == null) {
			return [];
		}
		final declared = Lambda.find(known.taxonomies, line -> line.className == taxonomy.className);
		return declared == null ? [] : [for (name in ["post", "page"]) if (declared.postTypes.indexOf(name) >= 0) name];
	}

	/**
		The post type of a post record that `Posts.find` or `Posts.list`
		returns: `PostOf<C>` for the post type class `C`, through typedefs and
		`Null`, or `Post` for core's posts and pages.
	**/
	static function recordType(type:Type, post:Expr):ReadType {
		var current = type;
		while (true) {
			switch current {
				case TAbstract(reference, [inner]) if (reference.get().pack.length == 0 && reference.get().name == "Null"):
					current = inner;
				case TType(reference, parameters):
					final definition = reference.get();
					final path = definition.pack.concat([definition.name]).join(".");
					if (path == "wordpresshx.api.Post") {
						return CoreRecord;
					}
					if (path == "wordpresshx.api.PostOf" && parameters.length == 1) {
						switch Context.follow(parameters[0]) {
							case TInst(owner, []):
								return pluginType(owner, PluginError.quote(ExprTools.toString(post)), "`Terms.forPost` post", post.pos);
							case _:
						}
					}
					current = Context.follow(current, true);
				case TAnonymous(_.get() => {status: AExtend(_.get() => bases)}):
					// `PostOf<Task> & WithAuthor`: the post among the records that it joins.
					final post = Lambda.find(bases, base -> TypedWriteMacros.recordOf(base) != null);
					if (post == null) {
						break;
					}
					current = post;
				case TLazy(resolve):
					current = resolve();
				case TMono(reference) if (reference.get() != null):
					current = reference.get();
				case _:
					break;
			}
		}
		return PluginErrors.TermsPostNotRead.fail("`Terms.forPost` post `" + PluginError.quote(ExprTools.toString(post)) + "` has the type `"
			+ PluginError.typeText(type) + "`, not `PostOf<T>` or `Post`",
			post.pos);
	}
}
#end
