package wordpresshx.plan;

import haxe.Exception;
import wordpresshx.plan.PluginPlan;

/**
	The JSON of the plugin plan, `wordpress-hx.plugin-plan.v30`, defined once
	for both directions. The `WordPress.plugin` macro writes a plan with
	`write` (in the Haxe macro interpreter), and `wphx` reads it back with
	`read` (in Node).

	Each plan type has one record below, which names each JSON field once
	with its codec and the field of the Haxe value it holds. The compiler
	checks that a record builds a complete value of its type.

	`read` checks shape only: every object has exactly its fields, every
	value its JSON type, and every closed name one of its values. What the
	values mean (identifiers, hook contracts, adapter name collisions) is
	checked where they are made, by the macro, and again by the wphx plan
	reader after `read`, both with `PluginPlanRules` and `PhpTargetRules`.

	To add a field to the plan, add it to its type in `PluginPlan` and one
	`r.field(...)` line to its record here.
**/
class PluginPlanCodec {
	public static inline final SCHEMA = "wordpress-hx.plugin-plan.v30";

	/** The plan as one line of JSON, without the final line feed. */
	public static function write(plan:PluginPlan):String {
		return PlanCodec.print(PLAN.codec.write(plan));
	}

	/** The plan in a parsed JSON document; throws `PlanCodecError` when the document does not have the plan's shape. */
	public static function read(json:PlanJson):PluginPlan {
		return PLAN.codec.read(json, "");
	}

	/**
		A block's context record as one line of JSON, compared with the
		class in each compile that uses it (`WordPress.checkPlannedContexts`).
	**/
	public static function contextText(context:PluginBlockContext):String {
		return PlanCodec.print(CONTEXT.codec.write(context));
	}

	/** One line in the shared context contract for the markup and private compiles. */
	public static function contextLine(block:PluginBlock):String {
		return block.name + " " + block.context.className + " " + contextText(block.context);
	}

	/**
		The settings pages as text that wphx gives the private compile, which
		derives the same text from the source and compares it line by line
		(`WordPress.collectSettingsPage`): for each page a `page` line without
		its settings, then for each setting a `setting` line without its
		sanitize method and a `sanitize` line with it. Each line is canonical
		JSON without source locations, which each compile names differently.
	**/
	public static function settingsText(pages:Array<PluginSettingsPage>):String {
		final lines:Array<String> = [];
		for (page in settingsLines(pages)) {
			lines.push("page " + page.page);
			for (setting in page.settings) {
				lines.push("setting " + setting.setting);
				lines.push("sanitize " + setting.sanitize);
			}
		}
		return lines.join("\n");
	}

	/** The pages of `settingsText`, or null when the text is not what it writes. */
	public static function readSettingsText(text:String):Null<Array<SettingsPageLines>> {
		final pages:Array<SettingsPageLines> = [];
		final lines = text.length == 0 ? [] : text.split("\n");
		var index = 0;
		while (index < lines.length) {
			final line = lines[index];
			if (!StringTools.startsWith(line, "page ")) {
				return null;
			}
			final settings:Array<SettingLines> = [];
			index++;
			while (index < lines.length && StringTools.startsWith(lines[index], "setting ")) {
				if (index + 1 >= lines.length || !StringTools.startsWith(lines[index + 1], "sanitize ")) {
					return null;
				}
				settings.push({setting: lines[index].substr("setting ".length), sanitize: lines[index + 1].substr("sanitize ".length)});
				index += 2;
			}
			pages.push({page: line.substr("page ".length), settings: settings});
		}
		return pages;
	}

	/**
		The plugin's post types and taxonomies as text that wphx gives the
		private compile, where `Posts.find`, `Posts.list` and `Terms.forPost`
		read the names that the generated registration uses: for each post
		type a line `postType <class> <name>` followed by
		` <field>=<meta key>=<type and default>` (`metaKind`) for each of its
		post meta fields, and for each taxonomy a line
		`taxonomy <class> <name>` followed by ` <post type name>` for each
		post type it is attached to. Every value is an identifier or a dotted
		path, so a space separates them.
	**/
	public static function contentText(postTypes:Array<PluginPostType>, taxonomies:Array<PluginTaxonomy>):String {
		final lines:Array<String> = [];
		for (postType in postTypes) {
			lines.push(["postType", postType.className, postType.name].concat([
				for (meta in postType.meta) [meta.field, meta.key, metaKind(meta.kind)].concat(meta.capability == null ? [] : [meta.capability]).join("=")
			]).join(" "));
		}
		for (taxonomy in taxonomies) {
			lines.push(["taxonomy", taxonomy.className, taxonomy.name].concat(taxonomy.postTypes).join(" "));
		}
		return lines.join("\n");
	}

	/**
		A post meta value's type and default as one word of `contentText`:
		`boolean:true`, `integer:-2`, or `string:` followed by the default's
		characters as two hexadecimal digits each (a default is printable
		ASCII, which `WordPress.plugin` checks), so that it holds no space.
		A closed set is `choice:` with its default and then each of its words.
	**/
	public static function metaKind(kind:PluginMetaKind):String {
		return switch kind {
			case StringMeta(text): "string:" + hex(text);
			case ChoiceMeta(text, words): ["choice", hex(text)].concat([for (word in words) hex(word)]).join(":");
			case BoolMeta(value): "boolean:" + (value ? "true" : "false");
			case IntMeta(value): "integer:" + value;
		};
	}

	static function hex(text:String):String {
		return [
			for (index in 0...text.length)
				StringTools.hex(StringTools.fastCodeAt(text, index), 2)
		].join("");
	}

	/** The post types and taxonomies of `contentText`, or null when the text is not what it writes. */
	public static function readContentText(text:String):Null<ContentLines> {
		final postTypes:Array<PostTypeLine> = [];
		final taxonomies:Array<TaxonomyLine> = [];
		final lines = text.length == 0 ? [] : text.split("\n");
		for (line in lines) {
			final words = line.split(" ");
			if (words.length < 3 || words[1].length == 0 || words[2].length == 0) {
				return null;
			}
			switch words[0] {
				case "postType":
					final keys:Array<MetaKeyLine> = [];
					for (entry in words.slice(3)) {
						final parts = entry.split("=");
						if (parts.length < 3 || parts.length > 4 || parts.indexOf("") >= 0) {
							return null;
						}
						keys.push({
							field: parts[0],
							key: parts[1],
							kind: parts[2],
							capability: parts.length == 4 ? parts[3] : null
						});
					}
					postTypes.push({className: words[1], name: words[2], keys: keys});
				case "taxonomy":
					taxonomies.push({className: words[1], name: words[2], postTypes: words.slice(3)});
				case _:
					return null;
			}
		}
		return {postTypes: postTypes, taxonomies: taxonomies};
	}

	/** Each page of `settingsText` as its lines without their prefixes. */
	public static function settingsLines(pages:Array<PluginSettingsPage>):Array<SettingsPageLines> {
		return [
			for (page in pages)
				{
					page: line(SETTINGS_PAGE.codec.write(page), ["settings"]),
					settings: [
						for (setting in page.settings)
							{
								setting: line(SETTING.codec.write(setting), ["sanitize"]),
								sanitize: line(PlanCodec.nullable(CALLBACK.codec).write(setting.sanitize), [])
							}
					]
				}
		];
	}

	/** The keys of a merged source range. */
	static final RANGE_KEYS = ["endColumn", "endLine", "sourcePath", "startColumn", "startLine"];

	/** One line of `settingsText`: the JSON without `left` and without source ranges, also in the objects it holds. */
	static function line(json:PlanJson, left:Array<String>):String {
		return PlanCodec.print(withoutRanges(switch json {
			case PlanObject(fields): PlanObject([for (field in fields) if (left.indexOf(field.name) < 0) field]);
			case _: json;
		}));
	}

	static function withoutRanges(json:PlanJson):PlanJson {
		return switch json {
			case PlanObject(fields): PlanObject([
					for (field in fields)
						if (RANGE_KEYS.indexOf(field.name) < 0) {name: field.name, value: withoutRanges(field.value)}
				]);
			case PlanArray(values): PlanArray([for (value in values) withoutRanges(value)]);
			case _: json;
		};
	}

	static inline final PERMISSION_KIND = "plugin route permission must be public or capability";

	static final VALUE:PlanCodec<PluginHookValue> = PlanCodec.closed(PluginHookValue.ALL, value -> value,
		"plugin hook callback type is outside the native adapter types");

	static final CONTRACT_VALUE:PlanCodec<PluginContractValue> = PlanCodec.closed(PluginContractValue.ALL, value -> value,
		"plugin hook contract parameter type must be String, Int, Bool, WP_Post, Skipped, PostId, or PostOfType");

	static final HOOK_KIND:PlanCodec<PluginHookKind> = PlanCodec.closed([Action, Filter], kind -> kind, "plugin hook kind must be action or filter");

	// The five fields of a source range, written into the object that holds it.
	static final RANGE:PlanRecord<PluginSourceRange> = PlanRecord.sorted("plugin source range", (r:PlanFields<PluginSourceRange>) -> {
		endColumn: r.field("endColumn", PlanCodec.position, range -> range.endColumn),
		endLine: r.field("endLine", PlanCodec.position, range -> range.endLine),
		path: r.field("sourcePath", PlanCodec.text, range -> range.path),
		startColumn: r.field("startColumn", PlanCodec.position, range -> range.startColumn),
		startLine: r.field("startLine", PlanCodec.position, range -> range.startLine)
	});

	static final PHP:PlanRecord<PluginPhpOptions> = PlanRecord.sorted("plugin PHP options", (r:PlanFields<PluginPhpOptions>) -> {
		namespace: r.field("namespace", PlanCodec.text, php -> php.namespace)
	});

	/** A list of parameters (or record fields) whose messages name what they are, such as "plugin route handler parameter". */
	static function parameters(label:String):PlanCodec<Array<PluginHookParameter>> {
		return PlanCodec.list(PlanRecord.sorted(label, (r:PlanFields<PluginHookParameter>) -> {
			name: r.field("name", PlanCodec.text, parameter -> parameter.name),
			type: r.field("type", VALUE, parameter -> parameter.type)
		}).codec, label + "s must be an array");
	}

	/** The arguments of a hook contract, each a name and what the hook passes there. */
	static function contractParameters():PlanCodec<Array<PluginContractParameter>> {
		return PlanCodec.list(PlanRecord.sorted("plugin hook contract parameter", (r:PlanFields<PluginContractParameter>) -> {
			name: r.field("name", PlanCodec.text, parameter -> parameter.name),
			type: r.field("type", CONTRACT_VALUE, parameter -> parameter.type)
		}).codec, "plugin hook contract parameters must be an array");
	}

	/** The settings objects a callback, route handler, or render function takes, each a parameter name and a settings class. */
	static function settingsParameters(label:String):PlanCodec<Array<PluginSettingsParameter>> {
		return PlanCodec.list(PlanRecord.sorted(label, (r:PlanFields<PluginSettingsParameter>) -> {
			className: r.field("className", PlanCodec.text, parameter -> parameter.className),
			name: r.field("name", PlanCodec.text, parameter -> parameter.name)
		}).codec, label + "s must be an array");
	}

	static final CALLBACK:PlanRecord<PluginHookCallback> = PlanRecord.sorted("plugin hook callback", (r:PlanFields<PluginHookCallback>) -> {
		className: r.field("className", PlanCodec.text, callback -> callback.className),
		methodName: r.field("methodName", PlanCodec.text, callback -> callback.methodName),
		parameters: r.field("parameters", parameters("plugin hook callback parameter"), callback -> callback.parameters),
		settings: r.field("settings", settingsParameters("plugin hook callback settings parameter"), callback -> callback.settings),
		returnType: r.field("returnType", VALUE, callback -> callback.returnType),
		location: r.merged(RANGE, callback -> callback.location)
	});

	static final CONTRACT:PlanRecord<PluginHookContract> = PlanRecord.sorted("plugin hook contract", (r:PlanFields<PluginHookContract>) -> {
		hookName: r.field("hook", PlanCodec.text, contract -> contract.hookName),
		kind: r.field("kind", HOOK_KIND, contract -> contract.kind),
		parameters: r.field("parameters", contractParameters(), contract -> contract.parameters)
	});

	static final HOOK:PlanRecord<PluginHook> = PlanRecord.sorted("plugin compiler plan hook", (r:PlanFields<PluginHook>) -> {
		callback: r.field("callback", CALLBACK.codec, hook -> hook.callback),
		hookName: r.field("hook", PlanCodec.text, hook -> hook.hookName),
		kind: r.field("kind", HOOK_KIND, hook -> hook.kind),
		postType: r.field("postType", PlanCodec.nullable(PlanCodec.text), hook -> hook.postType),
		priority: r.field("priority", PlanCodec.integer, hook -> hook.priority)
	});

	static final PUBLIC_PERMISSION:PlanRecord<PluginRoutePermission> = PlanRecord.sorted("plugin route permission", (r:PlanFields<PluginRoutePermission>) -> {
		r.constant("kind", "public", PERMISSION_KIND);
		return RoutePublic;
	});

	/** The capability of a `RouteCapability` permission. */
	static final CAPABILITY_PERMISSION:PlanRecord<String> = PlanRecord.sorted("plugin route permission", (r:PlanFields<String>) -> {
		r.constant("kind", "capability", PERMISSION_KIND);
		return r.field("capability", PlanCodec.text, capability -> capability);
	});

	static final PERMISSION:PlanCodec<PluginRoutePermission> = new PlanCodec((permission:PluginRoutePermission) -> switch permission {
		case RoutePublic: PUBLIC_PERMISSION.codec.write(permission);
		case RouteCapability(name): CAPABILITY_PERMISSION.codec.write(name);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanObject(fields):
			switch Lambda.find(fields, candidate -> candidate.name == "kind") {
				case null: throw new PlanCodecError("plugin compiler plan is missing kind");
				case {value: PlanString("public")}: PUBLIC_PERMISSION.codec.read(json, field);
				case {value: PlanString("capability")}: RouteCapability(CAPABILITY_PERMISSION.codec.read(json, field));
				case {value: PlanString(_)}: throw new PlanCodecError(PERMISSION_KIND);
				case _: throw new PlanCodecError("plugin compiler plan kind must be a string");
			}
		case _:
			throw new PlanCodecError("plugin route permission must be an object");
	});

	static inline final RESPONSE_KIND = "plugin route response must be String, Int, Bool, an array of fields, or an object with items, strings, or ints";

	/** How the plan writes `ResponseRenderedContent`, which only a loader's result holds. */
	static inline final RENDERED_CONTENT = "RenderedContent";

	/** How the plan writes `ResponseUrl`, which only a loader's result holds. */
	static inline final URL = "ValidatedUrl";

	/**
		A route response: a value type as its name (`"Int"`), a record as the
		array of its fields (`[{"name":"id","type":"Int"}]`, the form of a
		flat record since v8), an array as `{"items":<type>}`, and an enum
		abstract as its constants, `{"strings":["light","dark"]}` or
		`{"ints":[1,2]}` (since v14). A loader's result may also hold a post's
		rendered content, `"RenderedContent"`, and a link, `"ValidatedUrl"`.
	**/
	static final RESPONSE:PlanCodec<PluginResponse> = new PlanCodec((response:PluginResponse) -> switch response {
		case ResponseValue(type): RESPONSE_VALUE.write(type);
		case ResponseStringEnum(values): RESPONSE_STRINGS.codec.write(values);
		case ResponseIntEnum(values): RESPONSE_INTS.codec.write(values);
		case ResponseRenderedContent: PlanString(RENDERED_CONTENT);
		case ResponseUrl: PlanString(URL);
		case ResponseRecord(fields): PlanCodec.list(RESPONSE_FIELD.codec).write(fields);
		case ResponseList(item): RESPONSE_LIST.codec.write(item);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanString(RENDERED_CONTENT): ResponseRenderedContent;
		case PlanString(URL): ResponseUrl;
		case PlanString(_): ResponseValue(RESPONSE_VALUE.read(json, field));
		case PlanArray(_): ResponseRecord(PlanCodec.list(RESPONSE_FIELD.codec).read(json, field));
		case PlanObject(fields) if (Lambda.exists(fields, candidate -> candidate.name == "strings")):
			ResponseStringEnum(RESPONSE_STRINGS.codec.read(json, field));
		case PlanObject(fields) if (Lambda.exists(fields, candidate -> candidate.name == "ints")):
			ResponseIntEnum(RESPONSE_INTS.codec.read(json, field));
		case PlanObject(_): ResponseList(RESPONSE_LIST.codec.read(json, field));
		case _: throw new PlanCodecError(RESPONSE_KIND);
	});

	/** The constants of an enum abstract over String. */
	static final RESPONSE_STRINGS:PlanRecord<Array<String>> = PlanRecord.sorted("plugin route response enum", (r:PlanFields<Array<String>>) -> {
		return r.field("strings", PlanCodec.list(PlanCodec.text), values -> values);
	});

	/** The constants of an enum abstract over Int. */
	static final RESPONSE_INTS:PlanRecord<Array<Int>> = PlanRecord.sorted("plugin route response enum", (r:PlanFields<Array<Int>>) -> {
		return r.field("ints", PlanCodec.list(PlanCodec.integer), values -> values);
	});

	static final RESPONSE_VALUE:PlanCodec<PluginHookValue> = PlanCodec.closed([HookString, HookInt, HookBool], value -> value, RESPONSE_KIND);

	static final RESPONSE_FIELD:PlanRecord<PluginResponseField> = PlanRecord.sorted("plugin route handler response field",
		(r:PlanFields<PluginResponseField>) -> {
			name: r.field("name", PlanCodec.text, responseField -> responseField.name),
			type: r.field("type", RESPONSE, responseField -> responseField.type)
		});

	/** The item type of an array response. */
	static final RESPONSE_LIST:PlanRecord<PluginResponse> = PlanRecord.sorted("plugin route response array", (r:PlanFields<PluginResponse>) -> {
		return r.field("items", RESPONSE, item -> item);
	});

	/** One field of a route's JSON body: its name, whether the request may leave it out, and its JSON value (since v17). */
	static final BODY_FIELD:PlanRecord<PluginBodyField> = PlanRecord.sorted("plugin route handler body field", (r:PlanFields<PluginBodyField>) -> {
		name: r.field("name", PlanCodec.text, bodyField -> bodyField.name),
		optional: r.field("optional", PlanCodec.boolean, bodyField -> bodyField.optional),
		type: r.field("type", RESPONSE, bodyField -> bodyField.type)
	});

	/** The default of a query value: a JSON string, integer, or boolean. */
	static final QUERY_DEFAULT:PlanCodec<PluginQueryDefault> = new PlanCodec((value:PluginQueryDefault) -> switch value {
		case DefaultString(text): PlanString(text);
		case DefaultInt(number): PlanCodec.integer.write(number);
		case DefaultBool(flag): PlanBool(flag);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanString(text): DefaultString(text);
		case PlanNumber(_): DefaultInt(PlanCodec.integer.read(json, field));
		case PlanBool(flag): DefaultBool(flag);
		case _: throw new PlanCodecError("plugin route query default must be a string, an integer, or a boolean");
	});

	static final QUERY_DEFAULT_PRESENCE:PlanRecord<PluginQueryDefault> = PlanRecord.sorted("plugin route query presence",
		(r:PlanFields<PluginQueryDefault>) -> {
			return r.field("default", QUERY_DEFAULT, value -> value);
		});

	static inline final QUERY_PRESENCE_KIND = "plugin route query presence must be required, optional, or an object with a default";

	/** Whether the request must send a query value: `"required"`, `"optional"`, or `{"default": <value>}` (since v18). */
	static final QUERY_PRESENCE:PlanCodec<PluginQueryPresence> = new PlanCodec((presence:PluginQueryPresence) -> switch presence {
		case QueryRequired: PlanString("required");
		case QueryOptional: PlanString("optional");
		case QueryDefault(value): QUERY_DEFAULT_PRESENCE.codec.write(value);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanString("required"): QueryRequired;
		case PlanString("optional"): QueryOptional;
		case PlanObject(_): QueryDefault(QUERY_DEFAULT_PRESENCE.codec.read(json, field));
		case _: throw new PlanCodecError(QUERY_PRESENCE_KIND);
	});

	/** One field of a route's query values: its name, its value, and what the handler reads when the request leaves it out (since v18). */
	static final QUERY_FIELD:PlanRecord<PluginQueryField> = PlanRecord.sorted("plugin route handler query field", (r:PlanFields<PluginQueryField>) -> {
		name: r.field("name", PlanCodec.text, queryField -> queryField.name),
		presence: r.field("presence", QUERY_PRESENCE, queryField -> queryField.presence),
		type: r.field("type", RESPONSE, queryField -> queryField.type)
	});

	static final HANDLER:PlanRecord<PluginRouteHandler> = PlanRecord.sorted("plugin route handler", (r:PlanFields<PluginRouteHandler>) -> {
		body: r.field("body", PlanCodec.nullable(PlanCodec.list(BODY_FIELD.codec, "plugin route handler body must be null or an array")),
			handler -> handler.body),
		className: r.field("className", PlanCodec.text, handler -> handler.className),
		methodName: r.field("methodName", PlanCodec.text, handler -> handler.methodName),
		parameters: r.field("parameters", parameters("plugin route handler parameter"), handler -> handler.parameters),
		query: r.field("query", PlanCodec.nullable(PlanCodec.list(QUERY_FIELD.codec, "plugin route handler query must be null or an array")),
			handler -> handler.query),
		settings: r.field("settings", settingsParameters("plugin route handler settings parameter"), handler -> handler.settings),
		response: r.field("response", RESPONSE, handler -> handler.response),
		nullable: r.field("nullable", PlanCodec.boolean, handler -> handler.nullable),
		location: r.merged(RANGE, handler -> handler.location)
	});

	/** A route's HTTP method, `"GET"` before v17 and one of five since. */
	static final METHOD:PlanCodec<PluginRouteMethod> = PlanCodec.closed(PluginRouteMethod.ALL, method -> method,
		"plugin route method must be GET, POST, PUT, PATCH, or DELETE");

	static final ABILITY:PlanRecord<PluginAbility> = PlanRecord.sorted("plugin route ability", (r:PlanFields<PluginAbility>) -> {
		description: r.field("description", PlanCodec.text, ability -> ability.description),
		destructive: r.field("destructive", PlanCodec.nullable(PlanCodec.boolean), ability -> ability.destructive),
		idempotent: r.field("idempotent", PlanCodec.nullable(PlanCodec.boolean), ability -> ability.idempotent),
		label: r.field("label", PlanCodec.text, ability -> ability.label),
		name: r.field("name", PlanCodec.text, ability -> ability.name),
		showInMcp: r.field("showInMcp", PlanCodec.boolean, ability -> ability.showInMcp),
		showInRest: r.field("showInRest", PlanCodec.boolean, ability -> ability.showInRest)
	});

	static final ROUTE:PlanRecord<PluginRoute> = PlanRecord.sorted("plugin compiler plan route", (r:PlanFields<PluginRoute>) -> {
		ability: r.present("ability", ABILITY.codec, route -> route.ability),
		handler: r.field("handler", HANDLER.codec, route -> route.handler),
		method: r.field("method", METHOD, route -> route.method),
		namespace: r.field("namespace", PlanCodec.text, route -> route.namespace),
		path: r.field("path", PlanCodec.text, route -> route.path),
		permission: r.field("permission", PERMISSION, route -> route.permission)
	});

	static inline final SETTING_KIND = "plugin setting kind must be text or checkbox";

	static final TEXT_SETTING:PlanRecord<String> = PlanRecord.sorted("plugin setting kind", (r:PlanFields<String>) -> {
		r.constant("type", "text", SETTING_KIND);
		return r.field("default", PlanCodec.text, value -> value);
	});

	static final CHECKBOX_SETTING:PlanRecord<Bool> = PlanRecord.sorted("plugin setting kind", (r:PlanFields<Bool>) -> {
		r.constant("type", "checkbox", SETTING_KIND);
		return r.field("default", PlanCodec.boolean, value -> value);
	});

	/** A setting's kind and default, `{"default": "", "type": "text"}` or `{"default": true, "type": "checkbox"}`. */
	static final KIND:PlanCodec<PluginSettingKind> = new PlanCodec((kind:PluginSettingKind) -> switch kind {
		case TextSetting(value): TEXT_SETTING.codec.write(value);
		case CheckboxSetting(value): CHECKBOX_SETTING.codec.write(value);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanObject(fields):
			switch Lambda.find(fields, candidate -> candidate.name == "type") {
				case {value: PlanString("text")}: TextSetting(TEXT_SETTING.codec.read(json, field));
				case {value: PlanString("checkbox")}: CheckboxSetting(CHECKBOX_SETTING.codec.read(json, field));
				case _: throw new PlanCodecError(SETTING_KIND);
			}
		case _:
			throw new PlanCodecError("plugin setting kind must be an object");
	});

	static final SETTING:PlanRecord<PluginSetting> = PlanRecord.sorted("plugin setting", (r:PlanFields<PluginSetting>) -> {
		field: r.field("field", PlanCodec.text, setting -> setting.field),
		kind: r.field("kind", KIND, setting -> setting.kind),
		label: r.field("label", PlanCodec.text, setting -> setting.label),
		location: r.merged(RANGE, setting -> setting.location),
		name: r.field("name", PlanCodec.text, setting -> setting.name),
		namedOption: r.field("namedOption", PlanCodec.boolean, setting -> setting.namedOption),
		sanitize: r.field("sanitize", PlanCodec.nullable(CALLBACK.codec), setting -> setting.sanitize)
	});

	static final LOADER:PlanRecord<PluginLoader> = PlanRecord.sorted("plugin loader", (r:PlanFields<PluginLoader>) -> {
		attributesName: r.field("attributesName", PlanCodec.nullable(PlanCodec.text), loader -> loader.attributesName),
		className: r.field("className", PlanCodec.text, loader -> loader.className),
		contextName: r.field("contextName", PlanCodec.nullable(PlanCodec.text), loader -> loader.contextName),
		methodName: r.field("methodName", PlanCodec.text, loader -> loader.methodName),
		parameter: r.field("parameter", PlanCodec.text, loader -> loader.parameter),
		result: r.field("result", RESPONSE, loader -> loader.result),
		settings: r.field("settings", settingsParameters("plugin loader settings parameter"), loader -> loader.settings),
		location: r.merged(RANGE, loader -> loader.location)
	});

	static final SETTINGS_PAGE:PlanRecord<PluginSettingsPage> = PlanRecord.sorted("plugin settings page", (r:PlanFields<PluginSettingsPage>) -> {
		capability: r.field("capability", PlanCodec.text, page -> page.capability),
		className: r.field("className", PlanCodec.text, page -> page.className),
		location: r.merged(RANGE, page -> page.location),
		intro: r.field("intro", PlanCodec.nullable(CALLBACK.codec), page -> page.intro),
		introLoader: r.field("introLoader", PlanCodec.nullable(LOADER.codec), page -> page.introLoader),
		menuTitle: r.field("menuTitle", PlanCodec.text, page -> page.menuTitle),
		settings: r.field("settings", PlanCodec.list(SETTING.codec, "plugin settings page settings must be a non-empty array"), page -> page.settings),
		slug: r.field("slug", PlanCodec.text, page -> page.slug),
		title: r.field("title", PlanCodec.text, page -> page.title)
	});

	static inline final META_KIND = "plugin post meta kind must be string, boolean or integer";

	static final STRING_META:PlanRecord<String> = PlanRecord.sorted("plugin post meta kind", (r:PlanFields<String>) -> {
		r.constant("type", "string", META_KIND);
		return r.field("default", PlanCodec.text, value -> value);
	});

	static final BOOL_META:PlanRecord<Bool> = PlanRecord.sorted("plugin post meta kind", (r:PlanFields<Bool>) -> {
		r.constant("type", "boolean", META_KIND);
		return r.field("default", PlanCodec.boolean, value -> value);
	});

	static final INT_META:PlanRecord<Int> = PlanRecord.sorted("plugin post meta kind", (r:PlanFields<Int>) -> {
		r.constant("type", "integer", META_KIND);
		return r.field("default", PlanCodec.integer, value -> value);
	});

	static final CHOICE_META:PlanRecord<{word:String, words:Array<String>}> = PlanRecord.sorted("plugin post meta kind",
		(r:PlanFields<{word:String, words:Array<String>}>) -> {
			r.constant("type", "string", META_KIND);
			return {
				word: r.field("default", PlanCodec.text, value -> value.word),
				words: r.field("enum", PlanCodec.list(PlanCodec.text), value -> value.words)
			};
		});

	/**
		A post meta value's type, as `register_post_meta` names it, and its
		default: `{"default": "", "type": "string"}`, `{"default": false,
		"type": "boolean"}` or `{"default": 0, "type": "integer"}`; a closed
		set of words also has them, as its REST schema does:
		`{"default": "a", "enum": ["a", "b"], "type": "string"}`.
	**/
	static final META_KIND_CODEC:PlanCodec<PluginMetaKind> = new PlanCodec((kind:PluginMetaKind) -> switch kind {
		case StringMeta(value): STRING_META.codec.write(value);
		case BoolMeta(value): BOOL_META.codec.write(value);
		case IntMeta(value): INT_META.codec.write(value);
		case ChoiceMeta(word, words): CHOICE_META.codec.write({word: word, words: words});
	}, (json:PlanJson, field:String) -> switch json {
		case PlanObject(fields):
			switch Lambda.find(fields, candidate -> candidate.name == "type") {
				case {value: PlanString("string")} if (Lambda.exists(fields, candidate -> candidate.name == "enum")):
					final choice = CHOICE_META.codec.read(json, field);
					ChoiceMeta(choice.word, choice.words);
				case {value: PlanString("string")}: StringMeta(STRING_META.codec.read(json, field));
				case {value: PlanString("boolean")}: BoolMeta(BOOL_META.codec.read(json, field));
				case {value: PlanString("integer")}: IntMeta(INT_META.codec.read(json, field));
				case _: throw new PlanCodecError(META_KIND);
			}
		case _:
			throw new PlanCodecError("plugin post meta kind must be an object");
	});

	static final META:PlanRecord<PluginPostMeta> = PlanRecord.sorted("plugin post meta", (r:PlanFields<PluginPostMeta>) -> {
		capability: r.field("capability", PlanCodec.nullable(PlanCodec.text), meta -> meta.capability),
		field: r.field("field", PlanCodec.text, meta -> meta.field),
		key: r.field("key", PlanCodec.text, meta -> meta.key),
		kind: r.field("kind", META_KIND_CODEC, meta -> meta.kind),
		label: r.field("label", PlanCodec.text, meta -> meta.label),
		location: r.merged(RANGE, meta -> meta.location),
		namedKey: r.field("namedKey", PlanCodec.boolean, meta -> meta.namedKey),
		sanitize: r.field("sanitize", PlanCodec.nullable(CALLBACK.codec), meta -> meta.sanitize)
	});

	static final SUPPORT:PlanCodec<PluginPostTypeSupport> = PlanCodec.closed(PluginPostTypeSupport.ALL, support -> support,
		"plugin post type support is not a feature of register_post_type");

	static final POST_TYPE:PlanRecord<PluginPostType> = PlanRecord.sorted("plugin post type", (r:PlanFields<PluginPostType>) -> {
		className: r.field("className", PlanCodec.text, postType -> postType.className),
		hasArchive: r.field("hasArchive", PlanCodec.boolean, postType -> postType.hasArchive),
		hiddenFromVisitors: r.flag("hiddenFromVisitors", postType -> postType.hiddenFromVisitors),
		hierarchical: r.field("hierarchical", PlanCodec.boolean, postType -> postType.hierarchical),
		location: r.merged(RANGE, postType -> postType.location),
		menuIcon: r.field("menuIcon", PlanCodec.text, postType -> postType.menuIcon),
		meta: r.field("meta", PlanCodec.list(META.codec), postType -> postType.meta),
		name: r.field("name", PlanCodec.text, postType -> postType.name),
		namedSlug: r.flag("namedSlug", postType -> postType.namedSlug),
		namedType: r.field("namedType", PlanCodec.boolean, postType -> postType.namedType),
		plural: r.field("plural", PlanCodec.text, postType -> postType.plural),
		singular: r.field("singular", PlanCodec.text, postType -> postType.singular),
		slug: r.field("slug", PlanCodec.text, postType -> postType.slug),
		supports: r.field("supports", PlanCodec.list(SUPPORT), postType -> postType.supports)
	});

	static final TAXONOMY:PlanRecord<PluginTaxonomy> = PlanRecord.sorted("plugin taxonomy", (r:PlanFields<PluginTaxonomy>) -> {
		className: r.field("className", PlanCodec.text, taxonomy -> taxonomy.className),
		hierarchical: r.field("hierarchical", PlanCodec.boolean, taxonomy -> taxonomy.hierarchical),
		location: r.merged(RANGE, taxonomy -> taxonomy.location),
		name: r.field("name", PlanCodec.text, taxonomy -> taxonomy.name),
		namedSlug: r.flag("namedSlug", taxonomy -> taxonomy.namedSlug),
		namedTaxonomy: r.field("namedTaxonomy", PlanCodec.boolean, taxonomy -> taxonomy.namedTaxonomy),
		plural: r.field("plural", PlanCodec.text, taxonomy -> taxonomy.plural),
		postTypes: r.field("postTypes", PlanCodec.list(PlanCodec.text), taxonomy -> taxonomy.postTypes),
		singular: r.field("singular", PlanCodec.text, taxonomy -> taxonomy.singular),
		slug: r.field("slug", PlanCodec.text, taxonomy -> taxonomy.slug)
	});

	static final RENDER:PlanRecord<PluginRenderCall> = PlanRecord.sorted("plugin block render", (r:PlanFields<PluginRenderCall>) -> {
		attributesName: r.field("attributesName", PlanCodec.text, render -> render.attributesName),
		className: r.field("className", PlanCodec.text, render -> render.className),
		contentName: r.field("contentName", PlanCodec.nullable(PlanCodec.text), render -> render.contentName),
		contextName: r.field("contextName", PlanCodec.nullable(PlanCodec.text), render -> render.contextName),
		loader: r.field("loader", PlanCodec.nullable(LOADER.codec), render -> render.loader),
		methodName: r.field("methodName", PlanCodec.text, render -> render.methodName),
		settings: r.field("settings", settingsParameters("plugin block render settings parameter"), render -> render.settings),
		location: r.merged(RANGE, render -> render.location)
	});

	static inline final CONTEXT_KIND = "plugin block context field type must be String, Int, or Bool with a default of that type";

	static final CONTEXT_STRING:PlanRecord<String> = PlanRecord.sorted("plugin block context field type", (r:PlanFields<String>) -> {
		r.constant("type", "String", CONTEXT_KIND);
		return r.field("default", PlanCodec.text, value -> value);
	});

	static final CONTEXT_INT:PlanRecord<Int> = PlanRecord.sorted("plugin block context field type", (r:PlanFields<Int>) -> {
		r.constant("type", "Int", CONTEXT_KIND);
		return r.field("default", PlanCodec.integer, value -> value);
	});

	static final CONTEXT_BOOL:PlanRecord<Bool> = PlanRecord.sorted("plugin block context field type", (r:PlanFields<Bool>) -> {
		r.constant("type", "Bool", CONTEXT_KIND);
		return r.field("default", PlanCodec.boolean, value -> value);
	});

	/** A context field's type and default, such as `{"default": 0, "type": "Int"}` (since v20). */
	static final CONTEXT_VALUE:PlanCodec<PluginContextValue> = new PlanCodec((value:PluginContextValue) -> switch value {
		case ContextString(text): CONTEXT_STRING.codec.write(text);
		case ContextInt(number): CONTEXT_INT.codec.write(number);
		case ContextBool(flag): CONTEXT_BOOL.codec.write(flag);
	}, (json:PlanJson, field:String) -> switch json {
		case PlanObject(fields):
			switch Lambda.find(fields, candidate -> candidate.name == "type") {
				case {value: PlanString("String")}: ContextString(CONTEXT_STRING.codec.read(json, field));
				case {value: PlanString("Int")}: ContextInt(CONTEXT_INT.codec.read(json, field));
				case {value: PlanString("Bool")}: ContextBool(CONTEXT_BOOL.codec.read(json, field));
				case _: throw new PlanCodecError(CONTEXT_KIND);
			}
		case _:
			throw new PlanCodecError("plugin block context field type must be an object");
	});

	static final CONTEXT_FIELD:PlanRecord<PluginContextField> = PlanRecord.sorted("plugin block context field", (r:PlanFields<PluginContextField>) -> {
		key: r.present("key", PlanCodec.text, contextField -> contextField.key),
		name: r.field("name", PlanCodec.text, contextField -> contextField.name),
		value: r.field("value", CONTEXT_VALUE, contextField -> contextField.value)
	});

	static final CONTEXT:PlanRecord<PluginBlockContext> = PlanRecord.sorted("plugin block context", (r:PlanFields<PluginBlockContext>) -> {
		className: r.field("className", PlanCodec.text, blockContext -> blockContext.className),
		fields: r.field("fields", PlanCodec.list(CONTEXT_FIELD.codec, "plugin block context fields must be an array"), blockContext -> blockContext.fields)
	});

	static final BLOCK:PlanRecord<PluginBlock> = PlanRecord.sorted("plugin block", (r:PlanFields<PluginBlock>) -> {
		attributes: r.field("attributes", PlanCodec.text, block -> block.attributes),
		context: r.field("context", PlanCodec.nullable(CONTEXT.codec), block -> block.context),
		fields: r.field("fields", parameters("plugin block field"), block -> block.fields),
		location: r.merged(RANGE, block -> block.location),
		name: r.field("name", PlanCodec.text, block -> block.name),
		render: r.field("render", PlanCodec.nullable(RENDER.codec), block -> block.render),
		style: r.field("style", PlanCodec.nullable(PlanCodec.text), block -> block.style),
		viewScript: r.field("viewScript", PlanCodec.nullable(PlanCodec.text), block -> block.viewScript)
	});

	static final EDITOR_KIND:PlanCodec<PluginEditorKind> = PlanCodec.closed([Sidebar, Store, OnLoad, MetaPanel], kind -> kind,
		"plugin editor entry kind must be sidebar, store, onLoad or metaPanel");

	static final EDITOR:PlanRecord<PluginEditorExtension> = PlanRecord.sorted("plugin editor entry", (r:PlanFields<PluginEditorExtension>) -> {
		kind: r.field("kind", EDITOR_KIND, extension -> extension.kind),
		location: r.merged(RANGE, extension -> extension.location),
		name: r.field("name", PlanCodec.text, extension -> extension.name)
	});

	static final LIFECYCLE:PlanRecord<PluginLifecycle> = PlanRecord.sorted("plugin lifecycle", (r:PlanFields<PluginLifecycle>) -> {
		activate: r.field("activate", PlanCodec.nullable(CALLBACK.codec), lifecycle -> lifecycle.activate),
		deactivate: r.field("deactivate", PlanCodec.nullable(CALLBACK.codec), lifecycle -> lifecycle.deactivate),
		keepDataOnUninstall: r.field("keepDataOnUninstall", PlanCodec.boolean, lifecycle -> lifecycle.keepDataOnUninstall),
		uninstall: r.field("uninstall", PlanCodec.nullable(CALLBACK.codec), lifecycle -> lifecycle.uninstall)
	});

	static final NOTICE_TYPE:PlanCodec<PluginNoticeType> = PlanCodec.closed(PluginNoticeType.ALL, type -> type,
		"plugin admin notice type must be success, info, warning or error");

	static final NOTICE:PlanRecord<PluginAdminNotice> = PlanRecord.sorted("plugin admin notice", (r:PlanFields<PluginAdminNotice>) -> {
		capability: r.field("capability", PlanCodec.nullable(PlanCodec.text), notice -> notice.capability),
		dismissible: r.field("dismissible", PlanCodec.boolean, notice -> notice.dismissible),
		location: r.merged(RANGE, notice -> notice.location),
		message: r.field("message", CALLBACK.codec, notice -> notice.message),
		screens: r.field("screens", PlanCodec.list(PlanCodec.text), notice -> notice.screens),
		type: r.field("type", NOTICE_TYPE, notice -> notice.type)
	});

	/** A form field's type as Haxe writes it: `String`, `Int`, `Bool` or `PostOf<task.board.Task>`. */
	static final FORM_FIELD_TYPE:PlanCodec<PluginFormType> = new PlanCodec((type:PluginFormType) -> PlanString(PluginPlanRules.formTypeName(type)),
		(json:PlanJson, field:String) -> switch json {
			case PlanString("String"): FormValue(HookString);
			case PlanString("Int"): FormValue(HookInt);
			case PlanString("Bool"): FormValue(HookBool);
			case PlanString(text) if (StringTools.startsWith(text, "PostOf<") && StringTools.endsWith(text, ">")):
				FormPost(text.substring("PostOf<".length, text.length - 1));
			case _: throw new PlanCodecError("plugin admin action field type must be String, Int, Bool or PostOf<class>");
		});

	static final FORM_FIELD:PlanRecord<PluginFormField> = PlanRecord.sorted("plugin admin action field", (r:PlanFields<PluginFormField>) -> {
		name: r.field("name", PlanCodec.text, field -> field.name),
		type: r.field("type", FORM_FIELD_TYPE, field -> field.type)
	});

	static final ADMIN_ACTION:PlanRecord<PluginAdminAction> = PlanRecord.sorted("plugin admin action", (r:PlanFields<PluginAdminAction>) -> {
		capability: r.field("capability", PlanCodec.nullable(PlanCodec.text), action -> action.capability),
		fields: r.field("fields", PlanCodec.list(FORM_FIELD.codec, "plugin admin action fields must be a non-empty array"), action -> action.fields),
		form: r.field("form", PlanCodec.text, action -> action.form),
		handler: r.field("handler", LOADER.codec, action -> action.handler),
		name: r.field("name", PlanCodec.text, action -> action.name)
	});

	static final ADMIN_PAGE:PlanRecord<PluginAdminPage> = PlanRecord.sorted("plugin admin page", (r:PlanFields<PluginAdminPage>) -> {
		actions: r.field("actions", PlanCodec.list(ADMIN_ACTION.codec), page -> page.actions),
		body: r.field("body", CALLBACK.codec, page -> page.body),
		capability: r.field("capability", PlanCodec.text, page -> page.capability),
		loader: r.field("loader", PlanCodec.nullable(LOADER.codec), page -> page.loader),
		location: r.merged(RANGE, page -> page.location),
		slug: r.field("slug", PlanCodec.text, page -> page.slug),
		title: r.field("title", PlanCodec.text, page -> page.title)
	});

	static final PLAN:PlanRecord<PluginPlan> = PlanRecord.sorted("plugin compiler plan", (r:PlanFields<PluginPlan>) -> {
		r.constant("schema", SCHEMA, "plugin plan schema differs from the authenticated project");
		r.constant("kind", "plugin", "plugin plan kind differs from the authenticated project");
		return {
			slug: r.field("slug", PlanCodec.text, plan -> plan.slug),
			profile: r.field("profile", PlanCodec.text, plan -> plan.profile),
			name: r.field("name", PlanCodec.text, plan -> plan.name),
			description: r.field("description", PlanCodec.text, plan -> plan.description),
			version: r.field("version", PlanCodec.text, plan -> plan.version),
			author: r.field("author", PlanCodec.text, plan -> plan.author),
			license: r.field("license", PlanCodec.text, plan -> plan.license),
			updateUri: r.field("updateUri", PlanCodec.text, plan -> plan.updateUri),
			php: r.merged(PHP, plan -> plan.php),
			location: r.merged(RANGE, plan -> plan.location),
			hookContracts: r.field("hookContracts", PlanCodec.list(CONTRACT.codec), plan -> plan.hookContracts),
			hooks: r.field("hooks", PlanCodec.list(HOOK.codec), plan -> plan.hooks),
			routes: r.field("routes", PlanCodec.list(ROUTE.codec), plan -> plan.routes),
			settingsPages: r.field("settingsPages", PlanCodec.list(SETTINGS_PAGE.codec), plan -> plan.settingsPages),
			postTypes: r.field("postTypes", PlanCodec.list(POST_TYPE.codec), plan -> plan.postTypes),
			taxonomies: r.field("taxonomies", PlanCodec.list(TAXONOMY.codec), plan -> plan.taxonomies),
			blocks: r.field("blocks", PlanCodec.list(BLOCK.codec), plan -> plan.blocks),
			editor: r.field("editor", PlanCodec.list(EDITOR.codec), plan -> plan.editor),
			lifecycle: r.field("lifecycle", LIFECYCLE.codec, plan -> plan.lifecycle),
			notices: r.field("notices", PlanCodec.list(NOTICE.codec), plan -> plan.notices),
			adminPages: r.field("adminPages", PlanCodec.list(ADMIN_PAGE.codec), plan -> plan.adminPages),
			externPhp: r.field("externPhp", PlanCodec.list(PlanCodec.text), plan -> plan.externPhp)
		};
	});
}

/**
	One JSON value of the plan, closed like the CLI's
	`wordpresshx.cli.closedjson.JsonValue`. A number keeps its source text.
**/
enum PlanJson {
	PlanNull;
	PlanBool(value:Bool);
	PlanNumber(source:String);
	PlanString(value:String);
	PlanArray(items:Array<PlanJson>);
	PlanObject(fields:Array<PlanJsonField>);
}

typedef PlanJsonField = {
	final name:String;
	final value:PlanJson;
}

/** A plan document that does not have the plan's shape. */
class PlanCodecError extends Exception {
	public function new(message:String) {
		super(message);
	}
}

/**
	Writes one plan value as JSON and reads it back. `read` receives the name
	of the field that holds the value, for its messages.
**/
final class PlanCodec<T> {
	public final write:T->PlanJson;
	public final read:(json:PlanJson, field:String) -> T;

	public function new(write:T->PlanJson, read:(json:PlanJson, field:String) -> T) {
		this.write = write;
		this.read = read;
	}

	public static final text:PlanCodec<String> = new PlanCodec(value -> PlanString(value), (json, field) -> switch json {
		case PlanString(value): value;
		case _: throw new PlanCodecError("plugin compiler plan " + field + " must be a string");
	});

	/** A source line or column: an integer from 1 to the largest Haxe `Int`. */
	public static final position:PlanCodec<Int> = new PlanCodec(value -> PlanNumber(Std.string(value)), (json, field) -> switch json {
		case PlanNumber(source):
			if (!~/^[1-9][0-9]*$/.match(source)) {
				throw new PlanCodecError("plugin compiler plan " + field + " must be positive");
			}
			final value = Std.parseInt(source);
			if (value == null || value < 1 || source.length > 10 || Std.parseFloat(source) > 2147483647.0) {
				throw new PlanCodecError("plugin compiler plan " + field + " is outside the supported range");
			}
			value;
		case _: throw new PlanCodecError("plugin compiler plan " + field + " must be an integer");
	});

	/** A signed Haxe `Int`. */
	public static final integer:PlanCodec<Int> = new PlanCodec(value -> PlanNumber(Std.string(value)), (json, field) -> switch json {
		case PlanNumber(source):
			if (!~/^-?(?:0|[1-9][0-9]*)$/.match(source) || source.length > 11) {
				throw new PlanCodecError("plugin compiler plan " + field + " must be a signed integer");
			}
			final magnitude = Std.parseFloat(source);
			final value = Std.parseInt(source);
			if (value == null || magnitude > 2147483647.0 || magnitude < -2147483648.0) {
				throw new PlanCodecError("plugin compiler plan " + field + " is outside the Haxe Int range");
			}
			value;
		case _: throw new PlanCodecError("plugin compiler plan " + field + " must be an integer");
	});

	public static final boolean:PlanCodec<Bool> = new PlanCodec(value -> PlanBool(value), (json, field) -> switch json {
		case PlanBool(value): value;
		case _: throw new PlanCodecError("plugin compiler plan " + field + " must be a boolean");
	});

	/** A JSON array; `message` replaces the default message for a value that is not one. */
	public static function list<T>(item:PlanCodec<T>, ?message:String):PlanCodec<Array<T>> {
		return new PlanCodec((values:Array<T>) -> PlanArray([for (value in values) item.write(value)]), (json:PlanJson, field:String) -> switch json {
			case PlanArray(items): [for (value in items) item.read(value, field)];
			case _: throw new PlanCodecError(message == null ? "plugin compiler plan " + field + " must be an array" : message);
		});
	}

	/** A value or JSON `null`. */
	public static function nullable<T>(codec:PlanCodec<T>):PlanCodec<Null<T>> {
		return new PlanCodec((value:Null<T>) -> value == null ? PlanNull : codec.write(value), (json:PlanJson, field:String) -> switch json {
			case PlanNull: null;
			case _: codec.read(json, field);
		});
	}

	/** One of `values`, written as its name. */
	public static function closed<T>(values:Array<T>, name:T->String, message:String):PlanCodec<T> {
		return new PlanCodec((value:T) -> PlanString(name(value)), (json:PlanJson, field:String) -> {
			final found = text.read(json, field);
			for (value in values) {
				if (name(value) == found) {
					return value;
				}
			}
			throw new PlanCodecError(message);
		});
	}

	/**
		Compact JSON, keys in the order of each object. A string escapes `"`,
		`\\`, and every control character, as JSON requires: the short escapes
		where JSON has them and `\u00XX` otherwise. This matches what
		`haxe.Json.stringify` writes in the macro interpreter for every string a
		valid plan holds; it also escapes the other control characters, which
		that writes raw.
	**/
	public static function print(json:PlanJson):String {
		final output = new StringBuf();
		printValue(output, json);
		return output.toString();
	}

	static function printValue(output:StringBuf, json:PlanJson):Void {
		switch json {
			case PlanNull:
				output.add("null");
			case PlanBool(value):
				output.add(value ? "true" : "false");
			case PlanNumber(source):
				output.add(source);
			case PlanString(value):
				quote(output, value);
			case PlanArray(items):
				output.add("[");
				for (index in 0...items.length) {
					if (index > 0) {
						output.add(",");
					}
					printValue(output, items[index]);
				}
				output.add("]");
			case PlanObject(fields):
				output.add("{");
				for (index in 0...fields.length) {
					if (index > 0) {
						output.add(",");
					}
					quote(output, fields[index].name);
					output.add(":");
					printValue(output, fields[index].value);
				}
				output.add("}");
		}
	}

	static function quote(output:StringBuf, value:String):Void {
		output.add("\"");
		for (index in 0...value.length) {
			output.add(switch value.charCodeAt(index) {
				case "\"".code: "\\\"";
				case "\\".code: "\\\\";
				case "\n".code: "\\n";
				case "\r".code: "\\r";
				case "\t".code: "\\t";
				case 8: "\\b";
				case 12: "\\f";
				case code if (code < 0x20): "\\u00" + StringTools.hex(code, 2).toLowerCase();
				case _: value.charAt(index);
			});
		}
		output.add("\"");
	}
}

/** The post types and taxonomies of `PluginPlanCodec.contentText`. */
typedef ContentLines = {
	final postTypes:Array<PostTypeLine>;
	final taxonomies:Array<TaxonomyLine>;
}

/** One post type of `PluginPlanCodec.contentText`: its class, its name, and the meta key of each post meta field in order. */
typedef PostTypeLine = {
	final className:String;
	final name:String;
	final keys:Array<MetaKeyLine>;
}

/** One post meta field of a `PostTypeLine`: its meta key, its type and default as `PluginPlanCodec.metaKind` writes them, and the capability that `auth` asks for it. */
typedef MetaKeyLine = {
	final field:String;
	final key:String;
	final kind:String;
	final capability:Null<String>;
}

/** One taxonomy of `PluginPlanCodec.contentText`: its class, its name, and the names of the post types it is attached to. */
typedef TaxonomyLine = {
	final className:String;
	final name:String;
	final postTypes:Array<String>;
}

/** One settings page of `PluginPlanCodec.settingsText`: its `page` line and the lines of each setting. */
typedef SettingsPageLines = {
	final page:String;
	final settings:Array<SettingLines>;
}

/** One setting of `PluginPlanCodec.settingsText`: the setting without its sanitize method, and the sanitize method or `null`. */
typedef SettingLines = {
	final setting:String;
	final sanitize:String;
}

/**
	One record of the plan: a function that visits its fields once, through
	`PlanFields`, to write a value or to read one.
**/
final class PlanRecord<T> {
	public final codec:PlanCodec<T>;

	final build:PlanFields<T>->T;

	/** A record written with its keys sorted, as canonical JSON is. Every record of the plan is one. */
	public static function sorted<T>(label:String, build:PlanFields<T>->T):PlanRecord<T> {
		return new PlanRecord(label, build);
	}

	function new(label:String, build:PlanFields<T>->T) {
		this.build = build;
		codec = new PlanCodec(value -> {
			final fields:Array<PlanJsonField> = [];
			build(new PlanFields(Write(value), fields, []));
			fields.sort((left, right) -> left.name < right.name ? -1 : left.name > right.name ? 1 : 0);
			PlanObject(fields);
		}, (json, _) -> switch json {
			case PlanObject(fields):
				final taken:Array<String> = [];
				final value = build(new PlanFields(Read, fields, taken));
				for (field in fields) {
					if (taken.indexOf(field.name) < 0) {
						throw new PlanCodecError(PlanFields.CLOSED);
					}
				}
				value;
			case _:
				throw new PlanCodecError(label + " must be an object");
		});
	}

	/** Visit this record's fields inside another record's object. */
	@:allow(wordpresshx.plan.PlanFields)
	function visit(fields:PlanFields<T>):T {
		return build(fields);
	}
}

/** Whether a record's fields are visited to write a value or to read one. */
enum PlanFieldsMode<T> {
	Write(value:T);
	Read;
}

/**
	The fields of one record, visited once by its definition. When writing,
	each call reads the field from the value and adds its JSON; when reading,
	each call takes the field from the JSON object.
**/
final class PlanFields<T> {
	public static inline final CLOSED = "plugin compiler plan fields differ from the closed schema";

	final mode:PlanFieldsMode<T>;
	final fields:Array<PlanJsonField>;
	final taken:Array<String>;

	@:allow(wordpresshx.plan.PlanRecord)
	function new(mode:PlanFieldsMode<T>, fields:Array<PlanJsonField>, taken:Array<String>) {
		this.mode = mode;
		this.fields = fields;
		this.taken = taken;
	}

	public function field<F>(name:String, codec:PlanCodec<F>, get:T->F):F {
		return switch mode {
			case Write(value):
				final result = get(value);
				fields.push({name: name, value: codec.write(result)});
				result;
			case Read:
				codec.read(take(name), name);
		};
	}

	/** A field that the object leaves out when its value is null, so a plan that does not use it keeps its bytes. */
	public function present<F>(name:String, codec:PlanCodec<F>, get:T->Null<F>):Null<F> {
		return switch mode {
			case Write(value):
				final result = get(value);
				if (result != null) {
					fields.push({name: name, value: codec.write(result)});
				}
				result;
			case Read:
				Lambda.exists(fields, field -> field.name == name) ? codec.read(take(name), name) : null;
		};
	}

	/** A `Bool` that is written only when it is true, so that a plan without it stays as it was. */
	public function flag(name:String, get:T->Bool):Bool {
		return switch mode {
			case Write(value):
				final result = get(value);
				if (result) {
					fields.push({name: name, value: PlanBool(true)});
				}
				result;
			case Read: Lambda.exists(fields, field -> field.name == name) && PlanCodec.boolean.read(take(name), name);
		};
	}

	/** A nested record whose fields are written into this record's object. */
	public function merged<F>(record:PlanRecord<F>, get:T->F):F {
		return record.visit(new PlanFields(switch mode {
			case Write(value): Write(get(value));
			case Read: Read;
		}, fields, taken));
	}

	/** A string field that always holds `expected`; reading another value fails with `message`. */
	public function constant(name:String, expected:String, message:String):Void {
		switch mode {
			case Write(_):
				fields.push({name: name, value: PlanString(expected)});
			case Read:
				if (PlanCodec.text.read(take(name), name) != expected) {
					throw new PlanCodecError(message);
				}
		}
	}

	function take(name:String):PlanJson {
		for (field in fields) {
			if (field.name == name) {
				taken.push(name);
				return field.value;
			}
		}
		throw new PlanCodecError(CLOSED);
	}
}
