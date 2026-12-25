package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/**
	Native registration of a plugin's post types, their post meta, and its
	taxonomies.

	`register_taxonomies`, on `init` before the post types, calls
	`register_taxonomy` for each taxonomy with the names of its post types:
	public, in the REST API, with `show_admin_column`, its labels made as
	core makes those of categories or tags, its URL slug as the rewrite
	slug, and WordPress's default capabilities.

	`register_post_types`, on `init`, calls `register_post_type` for each
	type: public, in the REST API (so in the block editor), with the
	type's labels, translated with the plugin's slug as the text domain as
	core translates its own, its URL slug as the rewrite slug, and its
	editor features. A type that is hidden from visitors is not public: no
	pages, no rewrite rules and not in the REST API, whose posts
	controller would give a published post to everybody. WordPress shows
	it in wp-admin only to a user who may edit the posts of others: with
	the capabilities of posts, every contributor could read its list. A
	taxonomy that only such types have is not public either. Then `register_post_meta` for each of its meta values:
	single, with its type, label and default, in the type's REST API with
	the schema of its type (an `Int` also with Haxe's range, a closed set
	also with its words as the `enum`), and with a
	generated sanitize callback and a generated auth callback.

	The plugin's main file registers `activate_post_types` and
	`deactivate_post_types` with `register_activation_hook` and
	`register_deactivation_hook`. WordPress activates a plugin after
	`init`, so the first registers the taxonomies and the types itself
	before it flushes the rewrite rules, which then hold their URLs; the
	second unregisters the types and then the taxonomies before it
	flushes, so the rules no longer hold them.

	Each sanitize callback (`meta_sanitize_<type>_<field>`) accepts its value
	loosely, like a hook adapter: the REST API passes values that its
	schema validated, but other code can call `update_post_meta` with any
	value. A value of the meta's type goes through the field's typed Haxe
	method, in the private runtime, or is stored as it is. A `Bool` also
	takes the forms WordPress stores and copies (`'1'`, `''`, `'0'`, `1`,
	`0`) and is stored as `'1'` or `'0'`, and an `Int` takes its canonical
	decimal text, as for a hook argument. A closed set takes only its words.
	WordPress does not pass the post
	to a sanitize callback, so the stored value cannot be kept: any other
	value, and an `Int` method's result outside Haxe's range, is stored as
	the field's default, and `_doing_it_wrong()` reports it. So every
	stored value is one that the meta's REST schema accepts.

	Each auth callback (`meta_auth_<type>_<field>`) answers whether a user
	may add, change, or delete the value: only when the user may edit the
	post (`edit_post`), and has the field's capability when it has one.
	WordPress asks it through `map_meta_cap` for `add_post_meta`,
	`edit_post_meta`, and `delete_post_meta`, which also requires
	`edit_post` itself; the REST API checks those capabilities before it
	writes or deletes a meta value. The keys are protected (they start
	with `_`) by default, and without an auth callback WordPress would
	refuse every REST write of a protected key. Like any plugin's, its
	answer is the default that later filters on the same hook, and
	WordPress's own capability filters, can still change.

	A post type with a meta value that needs a capability also gets a
	filter on `rest_pre_insert_<type>` (`meta_rest_unchanged_<type>`),
	which WordPress runs for a REST update after the permission check and
	before it saves the post. The REST API skips the auth check for a value
	that would store what the stored row holds
	(WP_REST_Meta_Fields::is_meta_value_same_as_stored_value: the value
	sanitized, then as text, against the row's text); for a post without a
	row it shows the registered default instead (get_value), and the block
	editor sends every meta value it read. So for each such value the filter
	leaves the value out of the request's meta only when the user may not
	write it (`edit_post_meta`, as the REST API asks), the post stores no
	row, the post reads the registered default (`get_post_meta`, which
	another plugin's `default_post_metadata` filter could change), the
	value passes the field's REST schema, and the value, sanitized as the
	REST API sanitizes it (the schema's sanitizing, then `sanitize_meta`)
	and as text, equals the default as a row would hold it (`'1'` or `'0'`
	for a `Bool`): WordPress's own test, with the default in place of the
	row. It writes nothing. A create has no post ID yet and is left as it
	is.
**/
class PluginContentAdapter {
	/**
		The native registrations of the generated `register_taxonomies` and
		`register_post_types`, on `init` in that order: WordPress runs
		callbacks of one priority in the order they were added.
	**/
	public static function registrations(plan:PluginPlan):Array<WordPressHookRegistration> {
		final result = [];
		if (plan.taxonomies.length > 0) {
			result.push(new WordPressHookRegistration(Action, "init", id(PhpTargetRules.TAXONOMY_REGISTRATION_METHOD), 10, 0));
		}
		if (plan.postTypes.length > 0) {
			result.push(new WordPressHookRegistration(Action, "init", id(PhpTargetRules.postTypeRegistrationMethods()[0]), 10, 0));
		}
		for (postType in plan.postTypes) {
			if (gatedMeta(postType).length > 0) {
				result.push(new WordPressHookRegistration(Filter, "rest_pre_insert_" + postType.name,
					id(PhpTargetRules.metaRestUnchangedMethod(postType.name)), 10, 2));
			}
		}
		return result;
	}

	/** The meta values of `postType` that need a capability besides `edit_post` and that a REST request may send. */
	static function gatedMeta(postType:PluginPostType):Array<PluginPostMeta> {
		return postType.hiddenFromVisitors ? [] : [for (meta in postType.meta) if (meta.capability != null) meta];
	}

	/** The generated methods' logical signatures, in declaration order, for the private runtime manifest. */
	public static function signatures(plan:PluginPlan):Array<String> {
		final result = [
			for (name in PhpTargetRules.contentRegistrationMethods(plan.postTypes.length > 0, plan.taxonomies.length > 0))
				name + "():void"
		];
		for (postType in plan.postTypes) {
			for (meta in postType.meta) {
				// The value's type, and what the callback stores: a Bool as '1' or '0'.
				final stored = switch meta.kind {
					case BoolMeta(_): "string";
					case StringMeta(_) | IntMeta(_) | ChoiceMeta(_, _): phpTypeName(meta.kind);
				};
				result.push(PhpTargetRules.metaSanitizeMethod(postType.name, meta.field) + "(" + phpTypeName(meta.kind) + "):" + stored);
				result.push(PhpTargetRules.metaAuthMethod(postType.name, meta.field) + "(bool,string,int,int):bool");
			}
			if (gatedMeta(postType).length > 0) {
				result.push(PhpTargetRules.metaRestUnchangedMethod(postType.name) + "(mixed,mixed):mixed");
			}
		}
		return result;
	}

	/**
		Every generated method: the registration methods of the taxonomies and
		of the post types, the activation and deactivation methods, then each
		meta value's sanitize and auth callbacks; `privateClass` maps a Haxe
		class to its PHP class in the private runtime.
	**/
	public static function methods(plan:PluginPlan, privateClass:String->String):Array<PhpMethod> {
		if (plan.postTypes.length == 0 && plan.taxonomies.length == 0) {
			return [];
		}
		final pluginSource = PluginPhpTarget.source(plan.location);
		final names = PhpTargetRules.postTypeRegistrationMethods();
		final registerTaxonomies:Array<PhpStmt> = [
			for (taxonomy in plan.taxonomies)
				PhpExprStmt(PhpFunctionCall("\\register_taxonomy", [
					PhpString(taxonomy.name),
					PhpLongArray([for (postType in taxonomy.postTypes) {key: null, value: PhpString(postType)}]),
					taxonomyArguments(plan, taxonomy)
				]))
		];
		final register:Array<PhpStmt> = [];
		// Deactivation unregisters the post types, then the taxonomies.
		final unregister:Array<PhpStmt> = [];
		final callbacks:Array<PhpMethod> = [];
		for (postType in plan.postTypes) {
			register.push(PhpExprStmt(PhpFunctionCall("\\register_post_type", [PhpString(postType.name), postTypeArguments(plan, postType)])));
			unregister.push(PhpExprStmt(PhpFunctionCall("\\unregister_post_type", [PhpString(postType.name)])));
			for (meta in postType.meta) {
				final sanitizeMethod = PhpTargetRules.metaSanitizeMethod(postType.name, meta.field);
				final authMethod = PhpTargetRules.metaAuthMethod(postType.name, meta.field);
				register.push(PhpExprStmt(PhpFunctionCall("\\register_post_meta", [
					PhpString(postType.name),
					PhpString(meta.key),
					PhpLongArray([
						entry("type", PhpString(metaType(meta.kind))),
						entry("label", translated(plan, meta.label)),
						entry("single", PhpBool(true)),
						entry("default", defaultValue(meta.kind)),
						entry("show_in_rest", postType.hiddenFromVisitors ? PhpBool(false) : restExposure(meta.kind)),
						entry("sanitize_callback", selfCallable(sanitizeMethod)),
						entry("auth_callback", selfCallable(authMethod))
					])
				])));
				final callback = meta.sanitize;
				callbacks.push(sanitize(plan, postType, meta, sanitizeMethod, callback == null ? null : privateClass(callback.className)));
				callbacks.push(auth(postType, meta, authMethod));
			}
			final gated = gatedMeta(postType);
			if (gated.length > 0) {
				callbacks.push(restUnchanged(postType, gated, PhpTargetRules.metaRestUnchangedMethod(postType.name)));
			}
		}
		for (taxonomy in plan.taxonomies) {
			unregister.push(PhpExprStmt(PhpFunctionCall("\\unregister_taxonomy", [PhpString(taxonomy.name)])));
		}
		final flush = PhpExprStmt(PhpFunctionCall("\\flush_rewrite_rules", []));
		final methods:Array<PhpMethod> = [];
		final activate:Array<PhpStmt> = [];
		if (plan.taxonomies.length > 0) {
			methods.push(new PhpMethod(PhpPublic, true, false, id(PhpTargetRules.TAXONOMY_REGISTRATION_METHOD), [], pluginSource, PhpVoidType,
				registerTaxonomies));
			activate.push(PhpExprStmt(PhpStaticCall("self", PhpTargetRules.TAXONOMY_REGISTRATION_METHOD, [])));
		}
		if (plan.postTypes.length > 0) {
			methods.push(new PhpMethod(PhpPublic, true, false, id(names[0]), [], pluginSource, PhpVoidType, register));
			activate.push(PhpExprStmt(PhpStaticCall("self", names[0], [])));
		}
		methods.push(new PhpMethod(PhpPublic, true, false, id(names[1]), [], pluginSource, PhpVoidType, activate.concat([flush])));
		methods.push(new PhpMethod(PhpPublic, true, false, id(names[2]), [], pluginSource, PhpVoidType, unregister.concat([flush])));
		return methods.concat(callbacks);
	}

	/** The arguments of one `register_taxonomy`, in the order of its documentation. */
	static function taxonomyArguments(plan:PluginPlan, taxonomy:PluginTaxonomy):PhpExpr {
		final hidden = Lambda.foreach(taxonomy.postTypes, name -> Lambda.exists(plan.postTypes, type -> type.name == name && type.hiddenFromVisitors));
		final entries = [
			entry("labels", PhpLongArray([
				for (label in PluginPlanRules.taxonomyLabels(taxonomy.singular, taxonomy.plural, taxonomy.hierarchical))
					entry(label.key, translated(plan, label.text))
			])),
			entry("public", PhpBool(!hidden)),
			entry("hierarchical", PhpBool(taxonomy.hierarchical))
		];
		if (hidden) {
			entries.push(entry("show_ui", PhpBool(true)));
		}
		entries.push(entry("show_in_rest", PhpBool(!hidden)));
		entries.push(entry("show_admin_column", PhpBool(true)));
		if (hidden) {
			// WordPress gives the terms to who may assign them, by default every user who may write posts.
			entries.push(entry("capabilities", PhpLongArray([entry("assign_terms", PhpString("edit_others_posts"))])));
		}
		entries.push(entry("rewrite", rewrite(hidden, taxonomy.slug)));
		return PhpLongArray(entries);
	}

	/** The URL slug, or false for a type without pages: its rules would answer such a URL with the home page. */
	static function rewrite(hidden:Bool, slug:String):PhpExpr {
		return hidden ? PhpBool(false) : PhpLongArray([entry("slug", PhpString(slug))]);
	}

	/**
		The capabilities of a type that is hidden from visitors. WordPress
		asks these of the author of a post, and the first also of a user who
		opens the list or writes a new post; here each one is the capability
		to edit or delete the posts of others.
	**/
	static final HIDDEN_CAPABILITIES = [
		{own: "edit_posts", needed: "edit_others_posts"},
		{own: "edit_published_posts", needed: "edit_others_posts"},
		{own: "delete_posts", needed: "delete_others_posts"},
		{own: "delete_published_posts", needed: "delete_others_posts"}
	];

	/** The arguments of one `register_post_type`, in the order of its documentation. */
	static function postTypeArguments(plan:PluginPlan, postType:PluginPostType):PhpExpr {
		final hidden = postType.hiddenFromVisitors;
		final entries = [
			entry("labels", PhpLongArray([
				for (label in PluginPlanRules.postTypeLabels(postType.singular, postType.plural, postType.hierarchical))
					entry(label.key, translated(plan, label.text))
			])),
			entry("public", PhpBool(!hidden)),
			entry("hierarchical", PhpBool(postType.hierarchical))
		];
		if (hidden) {
			entries.push(entry("show_ui", PhpBool(true)));
		}
		entries.push(entry("show_in_rest", PhpBool(!hidden)));
		if (postType.menuIcon != "") {
			entries.push(entry("menu_icon", PhpString("dashicons-" + postType.menuIcon)));
		}
		if (hidden) {
			entries.push(entry("capabilities", PhpLongArray([
				for (capability in HIDDEN_CAPABILITIES)
					entry(capability.own, PhpString(capability.needed))
			])));
			// WordPress sets it itself only for a type without capabilities of its own.
			entries.push(entry("map_meta_cap", PhpBool(true)));
		}
		// WordPress gives an empty array its default features, title and editor; false gives none.
		entries.push(entry("supports", postType.supports.length == 0 ? PhpBool(false) : PhpLongArray([
			for (support in postType.supports)
				{key: null, value: PhpString(support)}
		])));
		entries.push(entry("has_archive", PhpBool(postType.hasArchive)));
		entries.push(entry("rewrite", rewrite(hidden, postType.slug)));
		return PhpLongArray(entries);
	}

	/** The REST exposure of a meta value: its type's schema, which for an `Int` also holds Haxe's range, and for a closed set its words. */
	static function restExposure(kind:PluginMetaKind):PhpExpr {
		final limits = schemaLimits(kind);
		return limits.length == 0 ? PhpBool(true) : PhpLongArray([entry("schema", PhpLongArray(limits))]);
	}

	/** What `restExposure` adds to the schema that WordPress makes from the meta's type: Haxe's range for an `Int`, the words of a closed set. */
	static function schemaLimits(kind:PluginMetaKind):Array<PhpArrayEntry> {
		return switch kind {
			case IntMeta(_): [
					entry("minimum", PhpInt(PluginPlanRules.MIN_META_INT)),
					entry("maximum", PhpInt(PluginPlanRules.MAX_META_INT))
				];
			case ChoiceMeta(_, words): [entry("enum", wordList(words))];
			case StringMeta(_) | BoolMeta(_): [];
		};
	}

	static function wordList(words:Array<String>):PhpExpr {
		return PhpLongArray([for (word in words) {key: null, value: PhpString(word)}]);
	}

	/** A PHP condition that holds when `value` is exactly one of `words`: a string in the same letter case, without other spaces. */
	public static function isWord(value:PhpExpr, words:Array<String>):PhpExpr {
		return PhpFunctionCall("\\in_array", [value, wordList(words), PhpBool(true)]);
	}

	/**
		One meta value's sanitize callback. A value of the meta's type goes
		through the field's typed Haxe method in `privateClass`, or is stored
		as it is when the field has none. Stock Haxe does not keep an `Int`
		within 32 bits on PHP, so the method's `Int` result is checked too.
		A `Bool` is stored as `'1'` or `'0'`: WordPress would store `false`
		as `''`, which its REST API refuses to reset with null. Every other
		value is reported, once for each call, and stored as the default, as
		`PluginHookAdapter` reports a mismatch.
	**/
	static function sanitize(plan:PluginPlan, postType:PluginPostType, meta:PluginPostMeta, name:String, privateClass:Null<String>):PhpMethod {
		final callback = meta.sanitize;
		final source = PluginPhpTarget.source(callback == null ? meta.location : callback.location);
		final value = PhpVar("value");
		final haxeMethod = callback == null || privateClass == null ? null : {className: privateClass, methodName: callback.methodName};
		final call = (accepted:PhpExpr) -> haxeMethod == null ? accepted : PhpStaticCall("\\" + haxeMethod.className, haxeMethod.methodName, [accepted]);
		final stored = (flag:Bool) -> haxeMethod == null ? PhpString(flag ? "1" : "0") : PhpTernary(PhpCastBool(call(PhpBool(flag))), PhpString("1"),
			PhpString("0"));
		final accepted:Array<PhpStmt> = switch meta.kind {
			case StringMeta(_):
				[
					PhpIf(PhpFunctionCall("\\is_string", [value]), [PhpReturn(haxeMethod == null ? value : PhpCastString(call(value)))])
				];
			case BoolMeta(_): [
					PhpIf(any([
						PhpBinop("===", PhpBool(true), value),
						PhpBinop("===", PhpString("1"), value),
						PhpBinop("===", PhpInt(1), value)
					]), [PhpReturn(stored(true))]),
					PhpIf(any([
						PhpBinop("===", PhpBool(false), value),
						PhpBinop("===", PhpString(""), value),
						PhpBinop("===", PhpString("0"), value),
						PhpBinop("===", PhpInt(0), value)
					]), [PhpReturn(stored(false))])
				];
			case IntMeta(_) if (haxeMethod == null): [
					PhpIf(PluginHookAdapter.hookIntCheck(null, value), [PhpReturn(PhpCastInt(value))])
				];
			case IntMeta(_): [
					PhpIf(PluginHookAdapter.hookIntCheck(null, value), [
						PhpLocal(SANITIZED, call(PhpCastInt(value))),
						PhpIf(haxeIntResultCheck(PhpVar(SANITIZED)), [PhpReturn(PhpVar(SANITIZED))])
					])
				];
			case ChoiceMeta(_, words): [
					PhpIf(isWord(value, words), haxeMethod == null ? [PhpReturn(value)] : [
						PhpLocal(SANITIZED, call(value)),
						PhpIf(isWord(PhpVar(SANITIZED), words), [PhpReturn(PhpVar(SANITIZED))])
					])
				];
		};
		final kind = switch meta.kind {
			case StringMeta(_): "text";
			case BoolMeta(_): "a Bool";
			case IntMeta(_): "an Int from -2147483648 to 2147483647";
			case ChoiceMeta(_, _): "one of its words";
		};
		final returned = switch meta.kind {
			case IntMeta(_) | ChoiceMeta(_, _) if (haxeMethod != null): ", or its sanitize method returned one";
			case _: "";
		};
		final message = plan.name + " (" + plan.slug + "): the post meta " + meta.key + " of the post type " + postType.name
			+ " was given a value that is not " + kind + returned + "; its default was stored.";
		final reporting = PhpStaticProperty("self", PluginHookAdapter.REPORTING);
		final report = PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
			PhpString(plan.php.namespace + "\\PrivateBridge::" + name),
			PhpString(message),
			PhpString(plan.version)
		]));
		final fallback = PhpReturn(storedDefault(meta.kind));
		// PHP's finally, written as a catch that clears the flag and rethrows.
		final body = accepted.concat([
			PhpIf(reporting, [fallback]),
			PhpAssign(reporting, PhpBool(true)),
			PhpTryCatch([report], "\\Throwable", "error", [PhpAssign(reporting, PhpBool(false)), PhpThrow(PhpVar("error"))]),
			PhpAssign(reporting, PhpBool(false)),
			fallback
		]);
		final summary = (callback == null ? "Stores " + kind : "Calls " + callback.methodName + " for " + kind) + " given to the post meta " + meta.key;
		final documentation = new PhpMethodDoc(summary + (meta.kind.match(BoolMeta(_)) ? ", as '1' or '0'" : "") + "; otherwise stores its default.", [
			new PhpDocParameter(id("value"), PhpDocType.mixed(), "Value to store for the post meta.")
		]);
		return new PhpMethod(PhpPublic, true, false, id(name), [PhpParameter.named(id("value"), null, false, false, PhpNull)], source, storedType(meta.kind),
			body, null, documentation);
	}

	/**
		A PHP condition that holds when `result`, what a Haxe method declared
		`Int` returned, is an int within Haxe's range. PHP turns an int
		calculation beyond its own range into a float, and stock Haxe declares
		the result only in a doc comment (`@return int`), so the method can
		return one. PHPStan believes that comment and refuses `is_int()` as
		always true; `(int) $result === $result` is the same check at run time.
		It comes after the range, because PHP 8.5 warns when it casts a float
		that no int can hold.
	**/
	static function haxeIntResultCheck(result:PhpExpr):PhpExpr {
		return all([
			PhpBinop(">=", result, PhpInt(PluginPlanRules.MIN_META_INT)),
			PhpBinop("<=", result, PhpInt(PluginPlanRules.MAX_META_INT)),
			PhpBinop("===", PhpCastInt(result), result)
		]);
	}

	/** The local that holds the result of a field's Haxe sanitize method for an `Int` or a closed set. */
	static inline final SANITIZED = "sanitized";

	/**
		One meta value's auth callback, which WordPress passes `$allowed`,
		`$meta_key`, `$object_id`, `$user_id`, `$cap` and `$caps`. It answers
		from the post and the user only: `$allowed`, false for a protected
		key, is not read. A user or post ID that is not a positive integer
		(or its canonical decimal text) is refused, so a value that PHP would
		turn into the ID 1, or 0, which `get_post` reads as the current post,
		never names a user or a post. Filters that run after it, and
		WordPress's own capability filters, can still change the answer.
	**/
	static function auth(postType:PluginPostType, meta:PluginPostMeta, name:String):PhpMethod {
		final user = PhpCastInt(PhpVar("user_id"));
		var check = PhpBinop("&&", PhpParenthesized(positiveId(PhpVar("user_id"))), PhpParenthesized(positiveId(PhpVar("object_id"))));
		check = PhpBinop("&&", check, PhpFunctionCall("\\user_can", [user, PhpString("edit_post"), PhpCastInt(PhpVar("object_id"))]));
		final capability = meta.capability;
		if (capability != null) {
			check = PhpBinop("&&", check, PhpFunctionCall("\\user_can", [user, PhpString(capability)]));
		}
		final who = "when the user may edit the post" + (capability == null ? "" : " and has the capability " + capability);
		final documentation = new PhpMethodDoc("Allows a user to add, change or delete the post meta " + meta.key + " of a " + postType.name + " only "
			+ who + ".", [
				new PhpDocParameter(id("allowed"), PhpDocType.mixed(), "Whether WordPress allows it so far; not read."),
				new PhpDocParameter(id("meta_key"), PhpDocType.mixed(), "The meta key; not read."),
				new PhpDocParameter(id("object_id"), PhpDocType.mixed(), "The post ID."),
				new PhpDocParameter(id("user_id"), PhpDocType.mixed(), "The user ID.")
			]);
		return new PhpMethod(PhpPublic, true, false, id(name), [
			PhpParameter.named(id("allowed"), null, false, false, PhpBool(false)),
			PhpParameter.named(id("meta_key"), null, false, false, PhpString("")),
			PhpParameter.named(id("object_id"), null, false, false, PhpInt(0)),
			PhpParameter.named(id("user_id"), null, false, false, PhpInt(0))
		], PluginPhpTarget.source(meta.location), PhpBoolType,
			[PhpReturn(check)], null, documentation);
	}

	/**
		The filter of a post type's REST updates, which WordPress passes the
		prepared post and the `WP_REST_Request`. For each meta value in
		`gated`, in declaration order, it leaves the value out of the
		request's meta when the user may not write it, the post stores no row
		for it and reads the registered default, the value passes the field's
		REST schema, and the value, sanitized and as text, equals the default
		as a row would hold it (`defaultText`); then it writes the meta back
		to the request once.
		The default itself is not sanitized, as WordPress does not sanitize a
		stored row before it compares, so a default that the field's Haxe
		method would change is never left out. It returns the prepared post as
		it was, also an earlier filter's `WP_Error`, and changes nothing for
		a create, whose prepared post has no `ID` yet, or for a request
		without meta.
	**/
	static function restUnchanged(postType:PluginPostType, gated:Array<PluginPostMeta>, name:String):PhpMethod {
		final prepared = PhpVar("prepared_post");
		final request = PhpVar("request");
		final meta = PhpVar("meta");
		final postId = PhpVar("post_id");
		final unchanged = PhpVar("unchanged");
		// A create's prepared post has no ID yet; an earlier filter may have returned a WP_Error.
		final notAnUpdate = any([
			PhpNot(PhpParenthesized(PhpInstanceOf(request, "\\WP_REST_Request"))),
			PhpNot(PhpParenthesized(PhpInstanceOf(prepared, "\\stdClass"))),
			PhpNot(PhpFunctionCall("\\property_exists", [prepared, PhpString("ID")]))
		]);
		final body:Array<PhpStmt> = [
			PhpIf(notAnUpdate, [PhpReturn(prepared)]),
			PhpLocal("post_id", PhpObjectProperty(prepared, "ID")),
			PhpLocal("meta", PhpMethodCall(request, "get_param", [PhpString("meta")])),
			PhpIf(PhpBinop("||", PhpNot(PhpParenthesized(positiveId(postId))), PhpNot(PhpFunctionCall("\\is_array", [meta]))), [PhpReturn(prepared)]),
			PhpAssign(postId, PhpCastInt(postId)),
			PhpLocal("unchanged", PhpBool(false))
		];
		final schema = PhpVar("schema");
		for (field in gated) {
			final key = PhpString(field.key);
			final value = PhpArrayRead(meta, key);
			final sanitized = PhpCastString(PhpFunctionCall("\\sanitize_meta", [
				key,
				PhpFunctionCall("\\rest_sanitize_value_from_schema", [value, schema]),
				PhpString("post"),
				PhpString(postType.name)
			]));
			body.push(PhpLocal("schema", restSchema(field.kind)));
			body.push(PhpIf(all([
				PhpFunctionCall("\\array_key_exists", [key, meta]),
				PhpNot(PhpFunctionCall("\\current_user_can", [PhpString("edit_post_meta"), postId, key])),
				PhpBinop("===", PhpNull, PhpFunctionCall("\\get_metadata_raw", [PhpString("post"), postId, key, PhpBool(false)])),
				// What the post reads is the registered default, unless another plugin's default_post_metadata filter changes it.
				PhpBinop("===", defaultValue(field.kind), PhpFunctionCall("\\get_post_meta", [postId, key, PhpBool(true)])),
				PhpBinop("===", PhpBool(true), PhpFunctionCall("\\rest_validate_value_from_schema", [value, schema])),
				PhpBinop("===", sanitized, PhpString(defaultText(field.kind)))
			]), [PhpUnset(PhpArrayRead(meta, key)), PhpAssign(unchanged, PhpBool(true))]));
		}
		body.push(PhpIf(unchanged, [PhpExprStmt(PhpMethodCall(request, "set_param", [PhpString("meta"), meta]))]));
		body.push(PhpReturn(prepared));
		final keys = [for (field in gated) field.key].join(", ");
		final summary = 'Leaves out of a REST update of a ${postType.name} each value of ${keys} that the user may not write and that would store the default of a post without a row.';
		final documentation = new PhpMethodDoc(summary, [
			new PhpDocParameter(id("prepared_post"), PhpDocType.mixed(), "The post that the REST API prepared."),
			new PhpDocParameter(id("request"), PhpDocType.mixed(), "The REST request.")
		], PhpDocType.mixed(), "The prepared post, unchanged.");
		return new PhpMethod(PhpPublic, true, false, id(name), [
			PhpParameter.named(id("prepared_post"), null, false, false, PhpNull),
			PhpParameter.named(id("request"), null, false, false, PhpNull)
		], PluginPhpTarget.source(postType.location), null, body, null, documentation);
	}

	/**
		The part of a meta value's REST schema that WordPress validates a value
		against: its type, and what `restExposure` registers (`schemaLimits`).
	**/
	static function restSchema(kind:PluginMetaKind):PhpExpr {
		return PhpLongArray([entry("type", PhpString(metaType(kind)))].concat(schemaLimits(kind)));
	}

	/**
		The default as a stored row would hold it, the text that WordPress
		compares a sanitized value with: `'1'` or `'0'` for a `Bool`, as the
		sanitize callback stores it, and the decimal text of an `Int`.
	**/
	static function defaultText(kind:PluginMetaKind):String {
		return switch kind {
			case StringMeta(text) | ChoiceMeta(text, _): text;
			case BoolMeta(value): value ? "1" : "0";
			case IntMeta(value): Std.string(value);
		};
	}

	/** A PHP condition that holds when `value` is a positive int, or the canonical decimal text of one. */
	static function positiveId(value:PhpExpr):PhpExpr {
		final canonical = PhpParenthesized(PhpBinop("&&", PhpFunctionCall("\\is_string", [value]), PhpBinop("===", PhpCastString(PhpCastInt(value)), value)));
		return PhpBinop("&&", PhpParenthesized(PhpBinop("||", PhpFunctionCall("\\is_int", [value]), canonical)), PhpBinop(">", PhpCastInt(value), PhpInt(0)));
	}

	/** The PHP type that a sanitize callback returns: a `Bool` is stored as `'1'` or `'0'`. */
	static function storedType(kind:PluginMetaKind):PhpType {
		return switch kind {
			case StringMeta(_) | BoolMeta(_) | ChoiceMeta(_, _): PhpStringType;
			case IntMeta(_): PhpIntType;
		};
	}

	/** The default as a sanitize callback stores it. */
	static function storedDefault(kind:PluginMetaKind):PhpExpr {
		return switch kind {
			case BoolMeta(value): PhpString(value ? "1" : "0");
			case StringMeta(_) | IntMeta(_) | ChoiceMeta(_, _): defaultValue(kind);
		};
	}

	static function metaType(kind:PluginMetaKind):String {
		return switch kind {
			case StringMeta(_) | ChoiceMeta(_, _): "string";
			case BoolMeta(_): "boolean";
			case IntMeta(_): "integer";
		};
	}

	static function phpTypeName(kind:PluginMetaKind):String {
		return switch kind {
			case StringMeta(_) | ChoiceMeta(_, _): "string";
			case BoolMeta(_): "bool";
			case IntMeta(_): "int";
		};
	}

	static function defaultValue(kind:PluginMetaKind):PhpExpr {
		return switch kind {
			case StringMeta(text) | ChoiceMeta(text, _): PhpString(text);
			case BoolMeta(value): PhpBool(value);
			case IntMeta(value): PhpInt(value);
		};
	}

	static function any(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("||", result, conditions[index]);
		}
		return result;
	}

	static function all(conditions:Array<PhpExpr>):PhpExpr {
		var result = conditions[0];
		for (index in 1...conditions.length) {
			result = PhpBinop("&&", result, conditions[index]);
		}
		return result;
	}

	static function selfCallable(method:String):PhpExpr {
		return PhpCallableArray(PhpClassConst("self", "class"), id(method));
	}

	/** `__( text, slug )`: the text in the site's language, as core translates its own post type labels. */
	static function translated(plan:PluginPlan, text:String):PhpExpr {
		return PhpFunctionCall("\\__", [PhpString(text), PhpString(plan.slug)]);
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
