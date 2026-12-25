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
	The compile-time half of `Ability({...})`, the fourth argument of a
	`Rest` route call: it reads what the route itself does not say into the
	plugin plan.
**/
@:access(wordpresshx.WordPress)
final class AbilityMacros {
	static inline final EXAMPLE = "Ability({label: \"Find a todo\", description: \"Returns the title of one todo.\"})";
	static final OPTIONS = ["label", "description", "name", "showInRest", "mcp", "destructive", "idempotent"];

	/**
		The route's ability, or null when the call has none. `route` names the
		route in reports, and `taken` holds the route of each ability name
		used so far.
	**/
	public static function read(expression:Null<Expr>, route:String, method:PluginRouteMethod, parts:Array<RestTemplatePart>,
			permission:PluginRoutePermission, taken:Map<String, String>):Null<PluginAbility> {
		if (expression == null || WordPress.isNullLiteral(expression)) {
			return null;
		}
		final values = AdminPageMacros.readFields(fields(expression, route), OPTIONS, "`Ability`", "Ability");
		final label = text(values, "label", expression.pos);
		final description = text(values, "description", expression.pos);
		final name = name(values.get("name"), route, method, parts, taken, expression.pos);
		final showInRest = flag(values, "showInRest");
		final mcp = flag(values, "mcp");
		if (permission.match(RoutePublic)) {
			for (option in ["showInRest", "mcp"]) {
				if (flag(values, option) == true) {
					PluginErrors.PublicAbilityShown.fail(route
						+ " is `Public`, and its ability sets `"
						+ option
						+ "`, which would let agents call it without a permission check", option,
						values.get(option).pos);
				}
			}
		}
		final destructive = flag(values, "destructive");
		if (method == RouteGet && destructive == true) {
			PluginErrors.ReadAbilityDestructive.fail(route + " is a `GET` route, so its ability only reads, but it sets `destructive`",
				values.get("destructive").pos);
		}
		return {
			name: name,
			label: label,
			description: description,
			showInRest: showInRest == true,
			mcp: mcp == true,
			destructive: destructive,
			idempotent: flag(values, "idempotent")
		};
	}

	static function fields(expression:Expr, route:String):Array<ObjectField> {
		return switch expression.expr {
			case EParenthesis(inner):
				fields(inner, route);
			case ECall({expr: EConst(CIdent("Ability")) | EField(_, "Ability")}, [{expr: EObjectDecl(fields)}]):
				fields;
			case _:
				PluginErrors.AbilityNotInPlace.fail("The fourth argument of " + route + " is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not `Ability` with an object literal",
					EXAMPLE, expression.pos);
		};
	}

	static function text(values:Map<String, Expr>, option:String, position:Position):String {
		final expression = values.get(option);
		final example = option == "label" ? "label: \"Find a todo\"" : "description: \"Returns the title of one todo.\"";
		if (expression == null) {
			PluginErrors.AbilityTextMissing.fail("`Ability` has no `" + option + "`, and an agent chooses an ability by its label and description", example,
				position);
		}
		final value = literal(expression, option, example);
		final problem = RestRules.abilityTextProblem(value);
		if (problem != null) {
			PluginErrors.AbilityTextInvalid.fail("`Ability` `" + option + "` `" + PluginError.quote(value) + "` " + problem, option, expression.pos);
		}
		return value;
	}

	static function literal(expression:Expr, option:String, example:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)): value;
			case _: PluginErrors.NotStringLiteral.fail("`Ability` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression))
					+ "`, not a string literal", example, expression.pos);
		};
	}

	static function name(expression:Null<Expr>, route:String, method:PluginRouteMethod, parts:Array<RestTemplatePart>, taken:Map<String, String>,
			position:Position):String {
		final derived = RestRules.abilityName(method, parts);
		final name = expression == null ? derived : literal(expression, "name", "name: \"" + derived + "\"");
		final at = expression == null ? position : expression.pos;
		if (!RestRules.validAbilityName(name)) {
			PluginErrors.AbilityNameInvalid.fail("`Ability` `name` `" + PluginError.quote(name) + "` is not lowercase words joined by hyphens", derived, at);
		}
		final other = taken.get(name);
		if (other != null) {
			PluginErrors.AbilityNameTwice.fail("The ability of " + route + " has the name `" + name + "`, as the ability of `" + other + "` above", at);
		}
		return name;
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
					PluginErrors.AbilityFlagNotLiteral.fail("`Ability` `" + option + "` is `" + PluginError.quote(ExprTools.toString(expression))
						+ "`, not the literal `true` or `false`",
						option, expression.pos);
			};
		};
	}
}
#end
