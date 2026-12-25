package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import wordpress.hx.build._internal.ClosedSet;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx._internal.TypedReadMacros;
import wordpresshx.plan.PluginPlan;

/** The post of a write by its type: a `PostOf<C>` of the post type class `C`, or a `Post`. */
private enum WrittenRecord {
	OwnPost(owner:Ref<ClassType>);
	CorePost;
}

/**
	The compile-time half of the writes of `Posts`: it finds the post type in
	the type of the post, or for a create in the name given, checks the
	fields against it, and expands to a call of `TypedWrites` with the names
	of the post type, the taxonomies and the meta keys, which come from the
	plan in the private compile, as for the reads (`TypedReadMacros`).
**/
@:access(wordpresshx.WordPress)
@:access(wordpresshx._internal.TypedReadMacros)
final class TypedWriteMacros {
	/** The classes with a write, in which `reportUnused` looks for a result that nothing uses. */
	static var writers:Array<Ref<ClassType>> = [];

	static var unusedCheckRegistered = false;

	/** The fields of a post of the plugin, and of a post or page of WordPress, which has no typed meta. */
	static final POST_FIELDS = [
		"title",
		"content",
		"excerpt",
		"slug",
		"status",
		"date",
		"author",
		"parent",
		"featuredImage",
		"terms",
		"meta"
	];

	static final CORE_FIELDS = POST_FIELDS.slice(0, POST_FIELDS.length - 1);

	/** The fields of `PostValues`; each other one is a `MoreField` in its `more`. */
	static final PLAIN_FIELDS = ["title", "content", "slug", "status", "terms", "meta"];

	/** The functions of `TypedWrites` that a write expands to: the function of `Posts`, and the cases of its result. */
	static final WRITES:Map<String, {name:String, cases:String}> = {
		final update = {name: "Posts.update", cases: "`Updated(post)`, `Refused(reason)` and `Failed(failure)`"};
		final create = {name: "Posts.create", cases: "`Created(post)`, `Refused(reason)` and `Failed(post, failure)`"};
			[
				"update" => update,
				"updateCore" => update,
				"create" => create,
				"createCore" => create,
				"restore" => {name: "Posts.restore", cases: update.cases},
				"restoreCore" => {name: "Posts.restore", cases: update.cases},
				"trash" => {name: "Posts.trash", cases: "`Removed`, `Refused(reason)` and `Failed`"},
				"deletePermanently" => {name: "Posts.deletePermanently", cases: "`Removed`, `Refused(reason)` and `Failed`"}
			];
	};

	/** WordPress's names of the fields that `Posts` writes. */
	static final COLUMNS = [
		"post_title" => "title",
		"post_content" => "content",
		"post_name" => "slug",
		"post_status" => "status",
		"post_excerpt" => "excerpt",
		"post_date" => "date",
		"post_date_gmt" => "date",
		"date_gmt" => "date",
		"post_author" => "author",
		"post_parent" => "parent",
		"featured_media" => "featuredImage",
		"thumbnail" => "featuredImage",
		"thumbnail_id" => "featuredImage",
		"meta_input" => "meta",
		"tax_input" => "terms",
		"category" => "terms",
		"categories" => "terms",
		"post_category" => "terms",
		"tags" => "terms",
		"tags_input" => "terms"
	];

	/** Fields of a post in `wp_insert_post` or the REST API that `Posts` does not write. */
	static final UNWRITTEN = [
		"password",
		"post_password",
		"menu_order",
		"comment_status",
		"ping_status",
		"template",
		"page_template",
		"sticky",
		"format"
	];

	static inline final EXAMPLE_VALUES = "{title: \"\"}";

	public static function update(post:Null<Expr>, fields:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = TypedReadMacros.shownName("update", checked);
		if (TypedReadMacros.quiet()) {
			final owner = displayedOwner(post);
			final record = displayedRecord(owner);
			return displayed([post], fields, owner, macro :wordpresshx.api.PostUpdate<$record>);
		}
		WordPress.refuseEmptyCall(name, [post, fields], name + "(task, " + EXAMPLE_VALUES + ")");
		final target = writtenPost(name, post, name + "(task, " + EXAMPLE_VALUES + ")", position);
		TypedReadMacros.requireArgument(fields, "`" + name + "` is called without fields",
			name + "(" + ExprTools.toString(post) + ", " + EXAMPLE_VALUES + ")", position);
		final values = postValues(name, fields, target.type);
		requireUse();
		final stored = target.stored;
		final call = switch target.type {
			case PluginType(owner, _, postType, meta):
				final reader = TypedReadMacros.metaReader(owner, meta, post.pos);
				macro @:privateAccess wordpresshx.api._internal.TypedWrites.update(wphxWritePost, $v{postType}, wphxWriteValues, $reader, $v{checked});
			case CoreType(_) | CoreRecord:
				macro @:privateAccess wordpresshx.api._internal.TypedWrites.updateCore(wphxWritePost, wphxWriteValues, $v{checked});
		};
		return macro @:pos(position) {
			final wphxWritePost = $stored;
			final wphxWriteValues:wordpresshx.api._internal.TypedWrites.PostValues = $values;
			$call;
		};
	}

	public static function create(postType:Null<Expr>, fields:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = TypedReadMacros.shownName("create", checked);
		if (TypedReadMacros.quiet()) {
			final reference = TypedReadMacros.displayedReference(postType);
			final record = reference.record;
			return displayed([reference.statement], fields, reference.owner, macro :wordpresshx.api.PostCreate<$record>);
		}
		final example = name + "(Task, " + EXAMPLE_VALUES + ")";
		WordPress.refuseEmptyCall(name, [postType, fields], example);
		final fieldsFirst = WordPress.isOmitted(fields) && postType != null && WordPress.unwrapped(postType).expr.match(EObjectDecl(_));
		TypedReadMacros.requireArgument(fieldsFirst ? null : postType, "`" + name + "` is called without a post type",
			fieldsFirst ? name
			+ "(Task, "
			+ PluginError.quote(ExprTools.toString(postType))
			+ ")" : example, position);
		TypedReadMacros.requireArgument(fields, "`"
			+ name
			+ "` is called without fields",
			name
			+ "("
			+ ExprTools.toString(postType)
			+ ", "
			+ EXAMPLE_VALUES
			+ ")", position);
		final type = TypedReadMacros.readType(postType, "`" + name + "` post type");
		final values = postValues(name, fields, type);
		requireUse();
		final call = switch type {
			case PluginType(owner, _, typeName, meta):
				final reader = TypedReadMacros.metaReader(owner, meta, postType.pos);
				macro @:privateAccess wordpresshx.api._internal.TypedWrites.create($v{typeName}, wphxWriteValues, $reader, $v{checked});
			case CoreType(_) | CoreRecord:
				macro @:privateAccess wordpresshx.api._internal.TypedWrites.createCore($v{TypedReadMacros.postTypeName(type)}, wphxWriteValues, $v{checked});
		};
		return macro @:pos(position) {
			final wphxWriteValues:wordpresshx.api._internal.TypedWrites.PostValues = $values;
			$call;
		};
	}

	/** `Posts.trash` or `Posts.deletePermanently`, as `act` names it. */
	public static function remove(act:String, post:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = TypedReadMacros.shownName(act, checked);
		if (TypedReadMacros.quiet()) {
			return TypedReadMacros.placeholder([post], macro :wordpresshx.api.PostRemoval);
		}
		final target = writtenPost(name, post, name + "(task)", position);
		requireUse();
		final stored = target.stored;
		final postTypes = switch target.type {
			case PluginType(_, _, postType, _): [postType];
			case CoreType(postType): [postType];
			case CoreRecord: ["post", "page"];
		};
		return macro @:pos(position) {
			final wphxWritePost = $stored;
			@:privateAccess wordpresshx.api._internal.TypedWrites.$act(wphxWritePost, $v{postTypes}, $v{checked});
		};
	}

	/** `Posts.restore`: the post by its type and ID, since no read returns one from the trash. */
	public static function restore(postType:Null<Expr>, id:Null<Expr>, checked:Bool):Expr {
		final position = Context.currentPos();
		final name = TypedReadMacros.shownName("restore", checked);
		if (TypedReadMacros.quiet()) {
			final reference = TypedReadMacros.displayedReference(postType);
			final record = reference.record;
			return TypedReadMacros.placeholder([reference.statement, id], macro :wordpresshx.api.PostUpdate<$record>);
		}
		final example = name + "(Task, id)";
		WordPress.refuseEmptyCall(name, [postType, id], example);
		TypedReadMacros.requireArgument(postType, "`" + name + "` is called without a post type", example, position);
		TypedReadMacros.requireArgument(id, "`" + name + "` is called without an id", example, position);
		final type = TypedReadMacros.readType(postType, "`" + name + "` post type");
		requireUse();
		return switch type {
			case PluginType(owner, _, typeName, meta):
				final reader = TypedReadMacros.metaReader(owner, meta, postType.pos);
				macro @:pos(position) {
					final wphxWriteId:Int = $id;
					@:privateAccess wordpresshx.api._internal.TypedWrites.restore(wphxWriteId, $v{typeName}, $reader, $v{checked});
				};
			case CoreType(_) | CoreRecord:
				macro @:pos(position) {
					final wphxWriteId:Int = $id;
					@:privateAccess wordpresshx.api._internal.TypedWrites.restoreCore(wphxWriteId, $v{TypedReadMacros.postTypeName(type)}, $v{checked});
				};
		};
	}

	/** The post of a write or of a read of its content, typed once, and its post type: a class of the plugin, or `CoreRecord` for a `Post`. */
	static function writtenPost(name:String, post:Null<Expr>, example:String, position:Position):{type:ReadType, stored:Expr} {
		TypedReadMacros.requireArgument(post, "`" + name + "` is called without a post", example, position);
		final typed = Context.typeExpr(post);
		final written = PluginError.quote(ExprTools.toString(post));
		final type = switch recordOf(typed.t) {
			case null:
				PluginErrors.UpdatePostNotTyped.fail("`" + name + "` post `" + written + "` has the type `" + PluginError.typeText(typed.t)
					+ "`, not `PostOf<T>` or `Post`", post.pos);
			case CorePost: CoreRecord;
			case OwnPost(owner): TypedReadMacros.pluginType(owner, written, "`" + name + "` post", post.pos, "a post type class that it declares");
		};
		return {type: type, stored: Context.storeTypedExpr(typed)};
	}

	/** What a post record is, through typedefs and `Null`: a `PostOf<C>`, a `Post`, or null for any other type. */
	static function recordOf(type:Type):Null<WrittenRecord> {
		return switch type {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): recordOf(inner);
			case TType(_.get() => {module: "wordpresshx.api.PostOf", name: "PostOf"}, [record]):
				switch Context.follow(record) {
					case TInst(owner, []) if (!owner.get().kind.match(KTypeParameter(_))): OwnPost(owner);
					case _: null;
				}
			case TType(_.get() => {module: "wordpresshx.api.Post", name: "Post"}, []): CorePost;
			case TType(_, _): recordOf(Context.follow(type, true));
			// `PostOf<Task> & WithAuthor`: the post among the records that it joins.
			case TAnonymous(_.get() => {status: AExtend(_.get() => bases)}):
				final post = Lambda.find(bases, base -> recordOf(base) != null);
				post == null ? null : recordOf(post);
			case TLazy(resolve): recordOf(resolve());
			case TMono(_.get() => bound) if (bound != null): recordOf(bound);
			case _: null;
		}
	}

	/** The fields of an object literal, at least one; Haxe itself refuses one given twice. */
	static function givenFields(subject:String, fields:Expr, example:String):Array<ObjectField> {
		return switch WordPress.unwrapped(fields).expr {
			case EObjectDecl(given) if (given.length > 0): given;
			case EObjectDecl(_) | EBlock([]):
				PluginErrors.UpdateFieldsForm.fail(subject + " no field", example, fields.pos);
			case _:
				PluginErrors.UpdateFieldsForm.fail(subject + " `" + PluginError.quote(ExprTools.toString(fields)) + "`, not an object literal", example,
					fields.pos);
		};
	}

	/** The `PostValues` of a write's fields, evaluated in the order they are written. */
	static function postValues(name:String, fields:Expr, type:ReadType):Expr {
		final core = !type.match(PluginType(_, _, _, _));
		final meta = switch type {
			case PluginType(_, _, _, meta) if (meta != null): meta;
			case _: [];
		};
		final known = core ? CORE_FIELDS : POST_FIELDS;
		final values:Array<ObjectField> = [];
		final items = givenFields("`" + name + "` is given", fields, EXAMPLE_VALUES);
		final dated = Lambda.exists(items, item -> item.field == "date" && !WordPress.isNullLiteral(item.expr));
		for (item in items) {
			final value = item.expr;
			final written = switch item.field {
				case "title" | "content" | "slug": macro @:pos(value.pos) ($value : Null<String>);
				case "status": statusValue(name, value, dated);
				case "excerpt": macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.excerpt(($value : Null<String>));
				case "date": dateValue(name, value);
				case "author": macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.author(($value : Null<Int>));
				case "parent":
					final refuse = subject -> PluginErrors.ParentNotHierarchical.report("`" + name + "` sets `parent`, but " + subject +
						" is not hierarchical", value.pos);
					if (type.match(CoreType("post"))) {
						refuse("the post type `Post`");
					}
					requireFeature(type, postType -> postType.hierarchical, className -> refuse("the post type `" + className + "`"));
					macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.parent(($value : Null<Int>));
				case "featuredImage":
					requireFeature(type, postType -> postType.supports.contains(SupportsThumbnail),
						className -> PluginErrors.ImageNotSupported.report("`" + name + "` sets `featuredImage`, but the post type `" + className
							+ "` has no featured image",
							WordPress.simpleName(className), value.pos));
					macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.featuredImage(($value : Null<Int>));
				case "terms": termValues(name, value, type);
				case "meta" if (!core): metaValues(name, value, type);
				case field:
					final ownMeta = Lambda.find(meta, own -> own.field == field);
					if (ownMeta != null) {
						PluginErrors.MetaFieldOutsideMeta.fail("`"
							+ name
							+ "` names the post meta field `"
							+ field
							+ "` beside the post's own fields",
							"meta: "
							+ exampleMeta(ownMeta, type), value.pos);
					}
					// `dateGmt`, as `PostOf` spells it, is `date_gmt`.
					final column = ~/[A-Z]/g.map(field, letter -> "_" + letter.matched(0).toLowerCase());
					final ours = COLUMNS[column];
					if (UNWRITTEN.indexOf(column) >= 0) {
						PluginErrors.PostFieldNotWritten.fail("`" + name + "` names `" + field + "`, which `Posts` cannot write yet", field, value.pos);
					}
					PluginErrors.UpdateUnknownField.fail("`" + name + "` names `" + field + "`, which is no field of a post",
						field, ours == null || known.indexOf(ours) < 0 ? PluginError.nameChoice(field,
						known) : "`" + ours + "`" + (ours == "terms" ? ", such as `"
							+ exampleTerms(type, StringTools.startsWith(column, "tag") ? "Tag" : "Category")
							+ "`" : ""),
						value.pos);
			};
			values.push({field: item.field, expr: written});
		}
		// Each value in a local first: the `MoreField`s go into one list, and the values are still evaluated in the order they are written.
		final statements:Array<Expr> = [];
		final more = Lambda.filter(values, value -> PLAIN_FIELDS.indexOf(value.field) < 0);
		if (more.length > 0) {
			for (value in values) {
				final local = "wphxWrite_" + value.field;
				statements.push({
					expr: EVars([
						{
							name: local,
							type: null,
							expr: value.expr,
							isFinal: true
						}
					]),
					pos: value.expr.pos
				});
				value.expr = macro @:pos(value.expr.pos) $i{local};
			}
		}
		final plain = Lambda.filter(values, value -> PLAIN_FIELDS.indexOf(value.field) >= 0);
		for (field in PLAIN_FIELDS) {
			if (!Lambda.exists(plain, value -> value.field == field)) {
				plain.push({field: field, expr: field == "terms" || field == "meta" ? macro [] : macro null});
			}
		}
		final list:Expr = {expr: EArrayDecl([for (value in more) value.expr]), pos: fields.pos};
		plain.push({field: "more", expr: more.length == 0 ? macro null : macro wordpresshx.api._internal.TypedWrites.more($list)});
		final written:Expr = {expr: EObjectDecl(plain), pos: fields.pos};
		if (statements.length == 0) {
			return written;
		}
		statements.push(written);
		return macro @:pos(fields.pos) $b{statements};
	}

	/** The date, as a `PostDate`: a text or a `Date` gets an error that shows how to say whose clock it is on. */
	static function dateValue(name:String, value:Expr):Expr {
		if (WordPress.isNullLiteral(value)) {
			return macro null;
		}
		final typed = Context.typeExpr(value);
		switch Context.follow(typed.t) {
			case TInst(_.get() => {pack: [], name: written = "String" | "Date"}, []):
				final text = ~/^("\d{4}-\d\d-\d\d|'\d{4}-\d\d-\d\d)(["'])$/.replace(ExprTools.toString(value), "$1T09:00$2");
				PluginErrors.DateNotPostDate.fail("`" + name + "` `date` `" + PluginError.quote(ExprTools.toString(value)) + "` is a `" + written
					+ "`, not a `PostDate`",
					written == "Date" ? "`PostDate.at("
					+ text
					+ ")`" : "`PostDate.site("
					+ text
					+ ")` for a date on the site's clock, or `PostDate.gmt("
					+ text
					+ ")` for one in UTC",
					value.pos);
			case _:
		}
		final stored = Context.storeTypedExpr(typed);
		return macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.date(($stored : Null<wordpresshx.api.PostDate>));
	}

	/**
		Report a field that the post type does not have, once the compile
		knows how `WordPress.plugin` declares the type. The private compile
		has only its name, after the typing compile checked it. WordPress's
		posts and pages both have a featured image.
	**/
	static function requireFeature(type:ReadType, has:PluginPostType->Bool, report:(className:String) -> Void):Void {
		final className = switch type {
			case PluginType(_, className, _, _) if (!Context.defined("php")): className;
			case _: return;
		};
		final check = () -> {
			final plugin = WordPress.collected;
			final declared = plugin == null ? null : Lambda.find(plugin.postTypes, postType -> postType.className == className);
			if (declared != null && !has(declared)) {
				report(className);
			}
		};
		if (WordPress.collected == null) {
			TypedReadMacros.defer(_ -> check());
		} else {
			check();
		}
	}

	/** The status, which must not be the constant `Future` without a date; a value that is `Future` when the code runs is refused then. */
	static function statusValue(name:String, value:Expr, dated:Bool):Expr {
		final status = macro @:pos(value.pos) ($value : Null<wordpresshx.api.PostStatus>);
		final typed = Context.typeExpr(status);
		if (!dated && WordPress.constantString(typed) == "future") {
			PluginErrors.WriteStatusFuture.fail("`" + name + "` sets the status `Future` without a date, which WordPress would publish at once", value.pos);
		}
		return Context.storeTypedExpr(typed);
	}

	/** `terms`: `{taxonomy: Topic, slugs: [...]}`, or a list of them for several taxonomies, as `TermsValue`s. */
	static function termValues(name:String, terms:Expr, type:ReadType):Expr {
		final example = exampleTerms(type, "Category");
		if (WordPress.isNullLiteral(terms)) {
			return macro [];
		}
		final items = switch WordPress.unwrapped(terms).expr {
			case EArrayDecl(items): items;
			case _: [terms];
		};
		final seen:Array<String> = [];
		final values = [
			for (item in items) {
				final given = givenFields("`" + name + "` `terms` is given", item, example);
				final taxonomy = Lambda.find(given, field -> field.field == "taxonomy");
				final slugs = Lambda.find(given, field -> field.field == "slugs");
				if (given.length != 2 || taxonomy == null || slugs == null) {
					PluginErrors.UpdateFieldsForm.fail("`"
						+ name
						+ (given.length == 1
							&& (taxonomy != null || slugs != null) ? "` `terms` gives no `" + (slugs == null ? "slugs" : "taxonomy") +
								"`" : "` `terms` has `" + [for (field in given) field.field].join("`, `") + "`, not `taxonomy` and `slugs`"),
						example, item.pos);
				}
				final resolved = TypedReadMacros.readTaxonomy(taxonomy.expr, "`" + name + "` `terms` taxonomy", type, "`" + name + "` writes");
				if (seen.indexOf(resolved.className) >= 0) {
					PluginErrors.OptionTwice.fail("`" + name + "` sets the terms of `" + resolved.written + "` twice", resolved.written, taxonomy.expr.pos);
				}
				seen.push(resolved.className);
				final value = slugs.expr;
				macro {taxonomy: $v{resolved.name}, slugs: @:pos(value.pos) ($value : Null<Array<String>>)};
			}
		];
		return macro $a{values};
	}

	/** `terms` with `core`, a taxonomy of WordPress, for a post of its own, and with a class of the plugin for another. */
	static function exampleTerms(type:ReadType, core:String):String {
		return "terms: {taxonomy: " + (type.match(CoreRecord | CoreType("post")) ? core : "Topic") + ", slugs: [\"news\"]}";
	}

	static function exampleMeta(field:PluginPostMeta, type:ReadType):String {
		return "{" + field.field + ": " + TypedReadMacros.exampleValue(field, type) + "}";
	}

	/** `meta`: each field given, in the order they are written, as a call of the `TypedWrites` function of its type. */
	static function metaValues(name:String, fields:Expr, type:ReadType):Expr {
		final owner = switch type {
			case PluginType(reference, className, postType, meta) if (meta != null): {
					type: reference,
					className: className,
					postType: postType,
					meta: meta
				};
			case _: null;
		};
		if (owner == null || WordPress.isNullLiteral(fields)) {
			// A class that cannot be a post type class: the check after typing fails the compile.
			return macro [];
		}
		if (owner.meta.length == 0) {
			PluginErrors.UpdateWithoutMeta.fail("`" + name + "` sets `meta` of `" + owner.className + "`, which has no fields",
				WordPress.simpleName(owner.className), fields.pos);
		}
		final view = TypedReadMacros.view(fields.pos);
		final declared = view == null ? null : Lambda.find(view.postTypes, line -> line.className == owner.className);
		final values = [
			for (item in givenFields("`" + name + "` `meta` is given", fields, "meta: " + exampleMeta(owner.meta[0], type))) {
				final value = item.expr;
				final field = Lambda.find(owner.meta, known -> known.field == item.field);
				if (field == null) {
					PluginErrors.UpdateUnknownField.fail("`" + name + "` `meta` names `" + item.field + "`, which the post type class `" + owner.className
						+ "` does not have", item.field,
						PluginError.nameChoice(item.field, [for (known in owner.meta) known.field]), value.pos);
				}
				final planned = declared == null ? null : Lambda.find(declared.keys, line -> line.field == field.field);
				final capability = planned == null ? null : planned.capability;
				switch field.kind {
					case StringMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.text($v{field.key}, ($value : Null<String>), $v{capability});
					case IntMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.number($v{field.key}, ($value : Null<Int>), $v{capability});
					case BoolMeta(_):
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.flag($v{field.key}, ($value : Null<Bool>), $v{capability});
					case ChoiceMeta(_, _):
						final valueType = ClosedSet.complexType(ClosedSet.ofField(owner.type.get(), field.field));
						macro @:pos(value.pos) wordpresshx.api._internal.TypedWrites.choice($v{field.key}, ($value : Null<$valueType>), $v{capability});
				}
			}
		];
		return macro $a{values};
	}

	/** The post type class of the post in an editor's request, or in the browser script's compile; null for a `Post`. */
	static function displayedOwner(post:Null<Expr>):Null<Ref<ClassType>> {
		final typed = post == null
			|| WordPress.isNullLiteral(post) ? null : try Context.typeExpr(post) catch (error:haxe.macro.Expr.Error) null;
		return switch typed == null ? null : recordOf(typed.t) {
			case OwnPost(owner): owner;
			case CorePost | null: null;
		};
	}

	static function displayedRecord(owner:Null<Ref<ClassType>>):ComplexType {
		if (owner == null) {
			return macro :wordpresshx.api.Post;
		}
		final record = Context.toComplexType(TInst(owner, []));
		return macro :wordpresshx.api.PostOf<$record>;
	}

	/** An editor's request, or the browser script's compile: the arguments typed, each value of a field on its own, then a throw with the result's type. */
	static function displayed(arguments:Array<Null<Expr>>, fields:Null<Expr>, owner:Null<Ref<ClassType>>, result:ComplexType):Expr {
		final statements = arguments.copy();
		switch fields == null ? null : WordPress.unwrapped(fields).expr {
			case EObjectDecl(given):
				for (field in given) {
					final value = field.expr;
					statements.push(switch field.field {
						case "status": macro @:pos(value.pos) ($value : Null<wordpresshx.api.PostStatus>);
						case "terms": TypedReadMacros.displayedTerms(value);
						case "meta": TypedReadMacros.displayedMeta(owner, value);
						case _: value;
					});
				}
			case _:
				statements.push(fields);
		}
		return TypedReadMacros.placeholder(statements, result);
	}

	/** Look, after typing, for a write in the current class whose result nothing uses. */
	static function requireUse():Void {
		final writer = Context.getLocalClass();
		if (writer != null) {
			writers.push(writer);
		}
		if (unusedCheckRegistered) {
			return;
		}
		unusedCheckRegistered = true;
		Context.onAfterTyping(_ -> {
			final checked:Array<String> = [];
			for (writer in writers) {
				final path = writer.toString();
				if (checked.indexOf(path) < 0) {
					checked.push(path);
					final owner = writer.get();
					final fields = owner.fields.get().concat(owner.statics.get());
					if (owner.constructor != null) {
						fields.push(owner.constructor.get());
					}
					for (field in fields) {
						final body = field.expr();
						if (body != null) {
							reportUnused(body, true, body.pos);
						}
					}
				}
			}
			writers = [];
		});
	}

	/** Report each write in `expression` that is a statement; `used` tells whether the value of `expression` itself is used. */
	static function reportUnused(expression:TypedExpr, used:Bool, position:Position):Void {
		switch expression.expr {
			case TCall({
				expr: TField(_, FStatic(_.get() => {module: "wordpresshx.api._internal.TypedWrites", name: "TypedWrites"}, _.get() => {name: act}))
			}, arguments) if (WRITES.exists(act)):
				if (!used) {
					final write = WRITES.get(act);
					PluginErrors.UpdateResultUnused.report("The result of `" + write.name + "` is not used, so nothing would tell that the write was refused",
						write.cases, position);
				}
				for (argument in arguments) {
					reportUnused(argument, true, argument.pos);
				}
			case TBlock(items):
				for (index in 0...items.length) {
					reportUnused(items[index], used && index == items.length - 1, expression.pos);
				}
			case TParenthesis(inner) | TMeta(_, inner):
				reportUnused(inner, used, position);
			case TIf(condition, then, otherwise):
				reportUnused(condition, true, condition.pos);
				reportUnused(then, used, then.pos);
				if (otherwise != null) {
					reportUnused(otherwise, used, otherwise.pos);
				}
			case TSwitch(subject, cases, fallback):
				reportUnused(subject, true, subject.pos);
				for (item in cases) {
					reportUnused(item.expr, used, item.expr.pos);
				}
				if (fallback != null) {
					reportUnused(fallback, used, fallback.pos);
				}
			case TTry(body, catches):
				reportUnused(body, used, body.pos);
				for (item in catches) {
					reportUnused(item.expr, used, item.expr.pos);
				}
			case TWhile(condition, body, _) | TFor(_, condition, body):
				reportUnused(condition, true, condition.pos);
				reportUnused(body, false, body.pos);
			case TFunction(definition):
				// A function's value leaves it through `return`.
				reportUnused(definition.expr, false, definition.expr.pos);
			case _:
				TypedExprTools.iter(expression, child -> reportUnused(child, true, child.pos));
		}
	}
}
#end
