package wordpresshx.cli.project;

import haxe.Resource;
import js.node.Buffer;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.scaffold.ScaffoldJson;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec.PlanCodec;
import wordpresshx.plan.PluginPlanCodec.PlanJson;
import wordpresshx.plan.PluginPlanCodec.PlanJsonField;
import wordpresshx.plan.PluginPlanRules.RestRules;

/** One file of the client package, by its path inside the package. */
typedef PluginRestClientFile = {
	final path:String;
	final bytes:Buffer;
}

/** One route as the client names it. */
private typedef ClientRoute = {
	/** What a caller writes, such as `GET /todos/{id}`. */
	final name:String;

	/** The path below the REST root, such as `/todo/v1/todos/{id}`. */
	final path:String;

	/** The path values whose own pattern may match a slash. */
	final slashes:Array<String>;

	final route:PluginRoute;
}

/** A path value as the planned pattern writes it: its name, its pattern, and where its group starts and ends. */
private typedef PathGroup = {
	final name:String;
	final pattern:String;
	final start:Int;
	final end:Int;
}

/**
	The npm package `<slug>-client`, through which code outside the plugin
	calls its REST routes with types: a Next.js or React site, a Node script,
	hand-written editor code. The plan has all it needs, so this is text from
	the plan and no further compile.

	- `index.d.ts` lists every route with what it takes and answers. Its
	  generic part is `assets/rest-client.d.ts`.
	- `index.js` holds the same routes as data, for the code of
	  `assets/rest-client.js`, which sends a request and checks the answer.

	A caller names a route by its method and path, as in `Rest.get`, and not
	by its Haxe handler: the path is the public contract, and a handler may be
	renamed or serve two routes.
**/
class PluginRestClient {
	static inline final GROUP = "(?P<";

	/**
		A pattern that cannot match a slash: letters, digits and `_`, ranges of
		them, `\d`, `\w`, `\.`, `\-`, a `-` that ends a class, groups and
		quantifiers. Every other pattern counts as one that may.
	**/
	static final SLASHLESS = ~/^(?:[a-z]-[a-z]|[A-Z]-[A-Z]|[0-9]-[0-9]|-\]|\\[dw.\-]|[A-Za-z0-9_\[\](){}|+*?,:])*$/;

	/** The package's files; none for a plugin without routes. */
	public static function files(plan:PluginPlan):Array<PluginRestClientFile> {
		if (plan.routes.length == 0) {
			return [];
		}
		final routes = clientRoutes(plan.routes);
		final heading = '// The REST routes of ${plan.slug} ${plan.version}. `wphx build` writes this file; change the routes in the plugin instead.\n\n';
		return [
			file("index.d.ts", heading + declarations(routes) + asset("wordpresshx-rest-client-types")),
			file("index.js", heading + table(routes) + asset("wordpresshx-rest-client")),
			file("package.json", ScaffoldJson.document(ScaffoldJson.object([
				ScaffoldJson.field("name", ScaffoldJson.text(plan.slug + "-client")),
				ScaffoldJson.field("version", ScaffoldJson.text(plan.version)),
				ScaffoldJson.field("description", ScaffoldJson.text("Typed client for the REST routes of the WordPress plugin " + plan.slug + ".")),
				ScaffoldJson.field("license", ScaffoldJson.text(plan.license)),
				// npm refuses to publish the package until its owner decides to and removes this.
				ScaffoldJson.field("private", ScaffoldJson.boolean(true)),
				ScaffoldJson.field("type", ScaffoldJson.text("module")),
				ScaffoldJson.field("sideEffects", ScaffoldJson.boolean(false)),
				ScaffoldJson.field("types", ScaffoldJson.text("./index.d.ts")),
				ScaffoldJson.field("exports", ScaffoldJson.object([
					ScaffoldJson.field(".", ScaffoldJson.object([
						ScaffoldJson.field("types", ScaffoldJson.text("./index.d.ts")),
						ScaffoldJson.field("default", ScaffoldJson.text("./index.js"))
					]))
				]))
			]), true))
		];
	}

	/**
		The routes for the editor compiles (`-D wordpress-hx-editor-routes`),
		where `Rest.use` and `Rest.call` name a route by its handler: a line
		for each with the handler, a tab and the route's name.
	**/
	public static function handlers(plan:PluginPlan):String {
		return [
			for (entry in clientRoutes(plan.routes))
				entry.route.handler.className
				+ "."
				+ entry.route.handler.methodName
				+ "\t"
				+ entry.name
				+ "\n"].join("");
	}

	/** The module that sends the requests of `Rest.use` and `Rest.call`: the client above, through WordPress's apiFetch. */
	public static function editorModule(plan:PluginPlan):String {
		return table(clientRoutes(plan.routes)) + asset("wordpresshx-rest-client") + asset("wordpresshx-rest-editor");
	}

	static function clientRoutes(routes:Array<PluginRoute>):Array<ClientRoute> {
		return [
			for (route in routes) {
				final groups = pathGroups(route.path);
				final path = template(route.path, groups);
				{
					// No two routes have one name (WPHX7243).
					name: route.method + " " + path,
					path: "/" + route.namespace + path,
					slashes: [
						for (group in groups)
							if (group.pattern != RestRules.STRING_PATTERN && !SLASHLESS.match(group.pattern)) group.name
					],
					route: route
				};
			}
		];
	}

	/**
		The path values of a planned path, which `RestRules.pattern` wrote from
		the template: each is a named group outside any other. Escapes and
		character classes are read as `RestRules.check` reads them.
	**/
	static function pathGroups(path:String):Array<PathGroup> {
		final groups:Array<PathGroup> = [];
		var depth = 0;
		var start = 0;
		var inClass = false;
		var index = 0;
		while (index < path.length) {
			switch path.charAt(index) {
				case "\\":
					index++;
				case "]":
					inClass = false;
				case _ if (inClass):
				case "[":
					inClass = true;
					// A ] right after [ or [^ is a literal member of the class.
					if (path.charAt(index + 1) == "^") {
						index++;
					}
					if (path.charAt(index + 1) == "]") {
						index++;
					}
				case "(":
					if (depth == 0) {
						start = index;
					}
					depth++;
				case ")":
					depth--;
					if (depth == 0) {
						final close = path.indexOf(">", start);
						groups.push({
							name: path.substring(start + GROUP.length, close),
							pattern: path.substring(close + 1, index),
							start: start,
							end: index + 1
						});
					}
				case _:
			}
			index++;
		}
		return groups;
	}

	/** The path with the name of each value in braces, and its literal text without the escape of `.`. */
	static function template(path:String, groups:Array<PathGroup>):String {
		final result = new StringBuf();
		var from = 0;
		for (group in groups) {
			result.add(path.substring(from, group.start).split("\\").join(""));
			result.add("{" + group.name + "}");
			from = group.end;
		}
		result.add(path.substr(from).split("\\").join(""));
		return result.toString();
	}

	/** `interface Routes`, one member for each route. */
	static function declarations(routes:Array<ClientRoute>):String {
		final output = new StringBuf();
		output.add("/** Each route by its method and path. A text is as the route sends it: a stored title may hold HTML. */\nexport interface Routes {\n");
		for (entry in routes) {
			final handler = entry.route.handler;
			output.add(switch entry.route.permission {
				case RoutePublic: "  /** Anyone may call it. */\n";
				case RouteCapability(name): '  /** Only for a user with the capability `$name`. */\n';
			});
			output.add("  " + quote(entry.name) + ": {\n");
			final params = parameters(handler);
			output.add(params.length == 0 ? "    params: Record<string, never>;\n" : "    params: {\n" + params.join("") + "    };\n");
			output.add("    answer: " + type(handler.response) + (handler.nullable ? " | null" : "") + ";\n  };\n");
		}
		output.add("}\n\n");
		return output.toString();
	}

	/** Path values, query values and body fields in one object: the plan has no name in two of them (WPHX7226, WPHX7232, WPHX7233). */
	static function parameters(handler:PluginRouteHandler):Array<String> {
		final lines = [
			for (parameter in handler.parameters)
				member(parameter.name, false, type(ResponseValue(parameter.type)))
		];
		for (field in handler.query ?? []) {
			lines.push(switch field.presence {
				case QueryRequired: member(field.name, false, type(field.type));
				case QueryOptional: member(field.name, true, type(field.type) + " | undefined");
				case QueryDefault(value):
					// */ in a text would end the comment.
					"      /** Left out, it is "
					+ printDefault(value).split("*/").join("*\\/")
					+ ". */\n"
					+ member(field.name, true, type(field.type) + " | undefined");
			});
		}
		for (field in handler.body ?? []) {
			lines.push(member(field.name, field.optional, type(field.type) + (field.optional ? " | null | undefined" : "")));
		}
		return lines;
	}

	static function member(name:String, optional:Bool, type:String):String {
		return "      " + name + (optional ? "?" : "") + ": " + type + ";\n";
	}

	static function printDefault(value:PluginQueryDefault):String {
		return switch value {
			case DefaultString(text): quote(text);
			case DefaultInt(number): Std.string(number);
			case DefaultBool(flag): flag ? "true" : "false";
		};
	}

	/** A JSON value as a TypeScript type. */
	static function type(response:PluginResponse):String {
		return switch response {
			case ResponseValue(HookInt): "number";
			case ResponseValue(HookBool): "boolean";
			case ResponseValue(HookString) | ResponseRenderedContent | ResponseUrl: "string";
			case ResponseValue(other): unsupported(other);
			case ResponseStringEnum(values): values.map(quote).join(" | ");
			case ResponseIntEnum(values): values.join(" | ");
			case ResponseList(item): "Array<" + type(item) + ">";
			case ResponseRecord(fields): "{ " + [for (field in fields) field.name + ": " + type(field.type)].join("; ") + " }";
		};
	}

	/** The routes as the data that `assets/rest-client.js` reads: its `Route` and `Shape`. */
	static function table(routes:Array<ClientRoute>):String {
		final output = new StringBuf();
		output.add("/** @type {Record<string, Route>} */\nconst routes = {\n");
		for (entry in routes) {
			final handler = entry.route.handler;
			final fields:Array<PlanJsonField> = [{name: "path", value: PlanString(entry.path)}];
			if (entry.slashes.length > 0) {
				fields.push({name: "slashes", value: PlanArray(entry.slashes.map(PlanString))});
			}
			final query = handler.query;
			if (query != null) {
				fields.push({name: "query", value: PlanArray([for (field in query) PlanString(field.name)])});
			}
			final body = handler.body;
			if (body != null) {
				fields.push({name: "body", value: PlanArray([for (field in body) PlanString(field.name)])});
			}
			if (handler.nullable) {
				fields.push({name: "nullable", value: PlanBool(true)});
			}
			fields.push({name: "answer", value: shape(handler.response)});
			output.add("  " + quote(entry.name) + ": " + PlanCodec.print(PlanObject(fields)) + ",\n");
		}
		output.add("};\n\n");
		return output.toString();
	}

	static function shape(response:PluginResponse):PlanJson {
		return switch response {
			case ResponseValue(HookInt): PlanString("integer");
			case ResponseValue(HookBool): PlanString("boolean");
			case ResponseValue(HookString) | ResponseRenderedContent | ResponseUrl: PlanString("string");
			case ResponseValue(other): unsupported(other);
			case ResponseStringEnum(values): PlanObject([{name: "oneOf", value: PlanArray(values.map(PlanString))}]);
			case ResponseIntEnum(values): PlanObject([
					{name: "oneOf", value: PlanArray([for (value in values) PlanNumber(Std.string(value))])}
				]);
			case ResponseList(item): PlanObject([{name: "list", value: shape(item)}]);
			// Pairs: in a JavaScript literal, a field named __proto__ would set the prototype.
			case ResponseRecord(fields): PlanObject([
					{name: "record", value: PlanArray([for (field in fields) PlanArray([PlanString(field.name), shape(field.type)])])}
				]);
		};
	}

	static function quote(text:String):String {
		return PlanCodec.print(PlanString(text));
	}

	static function asset(name:String):String {
		final source = Resource.getString(name);
		if (source == null) {
			throw new CliFailure("WPHX3304", "this wphx build has no " + name + " resource", 70, "metadata-emission");
		}
		return source;
	}

	static function unsupported<T>(value:PluginHookValue):T {
		throw new CliFailure("WPHX3304", "a REST route holds a " + value + " value, which has no JSON type", 6, "metadata-emission");
	}

	static function file(path:String, source:String):PluginRestClientFile {
		return {path: path, bytes: Buffer.from(source, "utf8")};
	}
}
