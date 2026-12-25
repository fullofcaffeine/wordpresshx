package wordpresshx._internal;

#if macro
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/**
	The compile-time half of a route's options record, whose one option is
	`ability`: it reads what the route itself does not say into the plugin
	plan.
**/
@:access(wordpresshx.WordPress)
final class AbilityMacros {
	/** An option with its value left to write; it shows a form, not a text to copy. */
	static inline final EXAMPLE = "ability: {name: \"...\", label: \"...\", description: \"...\"}";

	static final ROUTE_OPTIONS = ["ability"];
	static final OPTIONS = [
		"name",
		"label",
		"description",
		"showInRest",
		"showInMcp",
		"destructive",
		"idempotent"
	];

	/**
		The route's ability, or null when its options name none. `call` is the
		route call, such as `Rest.get`, and `route` the route as reports name
		it, such as `GET recipe-cards/v1/recipes/{id}`; `taken` holds the
		route of each ability name used so far.
	**/
	public static function read(options:Null<Expr>, call:String, method:PluginRouteMethod, route:String, permission:PluginRoutePermission,
			taken:Map<String, String>):Null<PluginAbility> {
		if (options == null || WordPress.isNullLiteral(options)) {
			return null;
		}
		final declared = AdminPageMacros.readFields(fields(options, "`" + call + "` options are", "{" + EXAMPLE + "}"), ROUTE_OPTIONS, "`" + call + "`", call);
		final ability = declared.get("ability");
		if (ability == null || WordPress.isNullLiteral(ability)) {
			return null;
		}
		final values = AdminPageMacros.readFields(fields(ability, "`ability` is", EXAMPLE), OPTIONS, "`ability`", "ability");
		final name = name(text(values, "name", "a verb and a noun for what `" + route + "` does, such as `find-recipe`; the plugin's slug is added in front",
			ability.pos),
			route, taken, values);
		final label = displayText(values, "label", "a short name for people for what `" + route + "` does", ability.pos);
		final description = displayText(values, "description",
			"one sentence that says what `" + route + (method == RouteGet ? "` returns and when to call it" : "` changes, what it returns and when to call it"),
			ability.pos);
		final showInRest = flag(values, "showInRest");
		final showInMcp = flag(values, "showInMcp");
		if (permission.match(RoutePublic)) {
			for (option in ["showInRest", "showInMcp"]) {
				if (flag(values, option) == true) {
					PluginErrors.PublicAbilityShown.fail("`"
						+ route
						+ "` is `Public`, and its ability sets `"
						+ option
						+ "`, which would let agents call it without a permission check",
						option, values.get(option).pos);
				}
			}
		}
		final destructive = flag(values, "destructive");
		if (method == RouteGet && destructive == true) {
			PluginErrors.ReadAbilityDestructive.fail("`" + route + "` is a `GET` route, so its ability only reads, but it sets `destructive`",
				values.get("destructive").pos);
		}
		return {
			name: name,
			label: label,
			description: description,
			showInRest: showInRest == true,
			showInMcp: showInMcp == true,
			destructive: destructive,
			idempotent: flag(values, "idempotent")
		};
	}

	/** The fields of a record written in the call; `subject` starts the report on another value. */
	static function fields(expression:Expr, subject:String, example:String):Array<ObjectField> {
		return switch expression.expr {
			case EObjectDecl(fields): fields;
			case _: PluginErrors.OptionsNotObject.fail(subject + " `" + PluginError.quote(ExprTools.toString(expression)) + "`, not an object literal",
					example, expression.pos);
		};
	}

	/** The string literal of an option that every ability has; `what` says what to write when it is missing. */
	static function text(values:Map<String, Expr>, option:String, what:String, position:Position):String {
		final expression = values.get(option);
		if (expression == null) {
			PluginErrors.AbilityTextMissing.fail("`ability` has no `" + option + "`", option, what, position);
		}
		return switch expression.expr {
			case EConst(CString(value, kind)) if (kind != SingleQuotes || value.indexOf("$") < 0): value;
			case _: PluginErrors.NotStringLiteral.fail("`ability` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not a string literal", option + ": \"...\"",
					expression.pos);
		};
	}

	static function displayText(values:Map<String, Expr>, option:String, what:String, position:Position):String {
		final value = text(values, option, what, position);
		final problem = RestRules.abilityTextProblem(value);
		if (problem != null) {
			PluginErrors.AbilityTextInvalid.fail("`ability` `" + option + "` `" + PluginError.quote(value) + "` " + problem, option, values.get(option).pos);
		}
		return value;
	}

	static function name(value:String, route:String, taken:Map<String, String>, values:Map<String, Expr>):String {
		final position = values.get("name").pos;
		if (!RestRules.validAbilityName(value)) {
			PluginErrors.AbilityNameInvalid.fail("`ability` `name` `" + PluginError.quote(value) + "` is not lowercase words joined by hyphens",
				cleanName(value), position);
		}
		final other = taken.get(value);
		if (other != null) {
			PluginErrors.AbilityNameTwice.fail("The ability of `" + route + "` has the name `" + value + "`, as the ability of `" + other + "` above",
				position);
		}
		return value;
	}

	/** What the author wrote as a valid name: without a namespace in front, and with words split at capitals and other characters. */
	static function cleanName(value:String):String {
		final own = ~/([a-z0-9])([A-Z])/g.replace(value.substr(value.lastIndexOf("/") + 1), "$1-$2").toLowerCase();
		final words = [for (word in ~/[^a-z0-9]+/g.split(own)) if (word.length > 0) word];
		return words.length == 0 ? "find-recipe" : words.join("-");
	}

	/** The literal `true` or `false`, or null for an option that the author left out. */
	static function flag(values:Map<String, Expr>, option:String):Null<Bool> {
		final expression = values.get(option);
		return if (expression == null) {
			null;
		} else {
			switch expression.expr {
				case EConst(CIdent("true")): true;
				case EConst(CIdent("false")): false;
				case _:
					PluginErrors.AbilityFlagNotLiteral.fail("`ability` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression))
						+ "`, not the literal `true` or `false`",
						option, expression.pos);
			};
		};
	}
}
#end
