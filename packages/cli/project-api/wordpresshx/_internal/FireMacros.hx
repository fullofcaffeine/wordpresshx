package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginErrors;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/**
	The compile-time half of `ActionHook.fire` and `FilterHook.apply`.

	The hook's name and contract come from the static field that declares it,
	the same one that `Hook.action` and `Hook.filter` register on. The PHP
	compile writes `do_action` or `apply_filters` with the literal name into
	the author's method, so that people and tools find an ordinary hook
	there. Every other compile types the arguments the same way, under the
	null safety of the project's code, which only the typing compile has.
**/
@:access(wordpresshx.WordPress)
final class FireMacros {
	public static function fire(self:Expr, arguments:Array<Expr>, isFilter:Bool):Expr {
		final position = Context.currentPos();
		final typed = Context.typeExpr(self);
		if (WordPress.isDisplayRequest()) {
			return displayedCall(typed.t, arguments, position);
		}
		final act = isFilter ? "apply" : "fire";
		final written = WordPress.unwrap(typed);
		final source = switch written.expr {
			case TField(_, FStatic(owner, field)): {
					owner: WordPress.publicClass(owner.get()),
					field: field.get(),
					// CoreHooks holds a reviewed hook as a second name of its field in Hooks.
					reference: WordPress.fieldReference(WordPress.reviewedAlias(owner.get(), field.get()).field)
				};
			case _: null;
		};
		final reference = source == null ? null : source.reference;
		if (source == null || reference == null) {
			return notAField(written, act, isFilter, self.pos);
		}
		final shown = source.owner.name + "." + source.field.name;
		requireOwnHook(reference.name, shown + "." + act, isFilter, self.pos);
		final declaration = source.owner.pack.concat([source.owner.name, source.field.name]).join(".");
		final contract = WordPress.declaredContract(isFilter, reference.name, reference.callbackType, declaration, position, position);
		if (arguments.length != contract.arguments.length) {
			PluginErrors.FiredArguments.fail("`" + shown + "." + act + "` is given " + WordPress.count(arguments.length, "argument")
				+ ", but the contract of `" + reference.name + "` has " + contract.arguments.length,
				WordPress.contractSignature(contract), position);
		}
		if (WordPress.isEditorCompile()) {
			final result = TypeTools.toComplexType(contract.result);
			final unavailable = macro(throw new haxe.exceptions.NotImplementedException("a plugin's own hooks have only a PHP backend"):$result);
			return {expr: EBlock(arguments.concat([unavailable])), pos: position};
		}
		final types = [
			for (argument in contract.arguments)
				WordPress.declaredValueType(argument.t, type -> "Argument `" + argument.name + "` has type `" + type + "`", position)
		];
		return Context.defined("php") ? phpCall(reference.name, arguments, types, isFilter, position) : unheardCall(arguments, types, isFilter, position);
	}

	/**
		`do_action( 'name', ... )`, or `apply_filters( 'name', ... )` with
		`PhpHooks` around it, which gets the value too and is the only reader
		of the result. The value is evaluated once, before the other arguments.
	**/
	static function phpCall(name:String, arguments:Array<Expr>, types:Array<PluginHookValue>, isFilter:Bool, position:Position):Expr {
		final passed = [
			for (index => argument in arguments) {
				final type = valueType(types[index]);
				macro @:pos(argument.pos) ($argument : $type);
			}
		];
		if (!isFilter) {
			final native = [macro $v{name}].concat(passed);
			return macro @:pos(position) wordpresshx.api._php.Native.doAction($a{native});
		}
		final value = passed[0];
		final native = [macro $v{name}, macro wphxValue].concat(passed.slice(1));
		final result = macro @:pos(position) wordpresshx.api._php.Native.applyFilters($a{native});
		final checked = switch types[0] {
			case HookInt: macro @:pos(position) wordpresshx.api._php.PhpHooks.integer($v{name}, wphxValue, $result);
			case HookBool: macro @:pos(position) wordpresshx.api._php.PhpHooks.flag($v{name}, wphxValue, $result);
			case _: macro @:pos(position) wordpresshx.api._php.PhpHooks.text($v{name}, wphxValue, $result);
		};
		return macro @:pos(position) {
			final wphxValue = $value;
			$checked;
		};
	}

	/** Each argument in a variable of its type, which null safety checks; then the value itself, for a filter. */
	static function unheardCall(arguments:Array<Expr>, types:Array<PluginHookValue>, isFilter:Bool, position:Position):Expr {
		final statements:Array<Expr> = [
			for (index => argument in arguments)
				{
					expr: EVars([
						{
							name: "wphxArgument" + index,
							type: valueType(types[index]),
							expr: argument,
							isFinal: true
						}
					]),
					pos: argument.pos
				}
		];
		statements.push(macro @:pos(position) wordpresshx.api._internal.FiredHooks.unheard());
		if (isFilter) {
			statements.push(macro @:pos(position) wphxArgument0);
		}
		return {expr: EBlock(statements), pos: position};
	}

	/** For an editor: a call of a function of the contract's type, so that it completes and shows the arguments. */
	static function displayedCall(hook:Type, arguments:Array<Expr>, position:Position):Expr {
		final callback = switch Context.follow(hook) {
			case TAbstract(_, [callback]): TypeTools.toComplexType(callback);
			case _: null;
		};
		return callback == null ? macro @:pos(position) $b{arguments} : macro @:pos(position) (null : $callback)($a{arguments});
	}

	/**
		A plugin fires its own hooks only: their names start with its slug, as
		WordPress's plugin handbook asks for every hook of a plugin. Code that
		listens to a hook of WordPress or of another plugin takes a call of it
		for that code's own event, such as a paid order.
	**/
	static function requireOwnHook(name:String, call:String, isFilter:Bool, position:Position):Void {
		final prefix = PluginPlanRules.optionPrefix(WordPress.requiredDefine("wordpress-hx-project-id", position));
		final ofWordPress = WordPress.reviewedField(name) != null || WordPress.coreHook(name) != null;
		if (!ofWordPress && StringTools.startsWith(name, prefix) && name.length > prefix.length) {
			return;
		}
		final reason = ofWordPress ? "a hook of WordPress" : "which does not start with `" + prefix + "`, so it is not a hook of this plugin";
		final suggested = StringTools.startsWith(name, prefix) ? prefix + "own_" + name.substr(prefix.length) : prefix + name;
		PluginErrors.ForeignHookFired.fail("`"
			+ call
			+ "` fires `"
			+ name
			+ "`, "
			+ reason,
			(isFilter ? "Hook.declareFilter" : "Hook.declareAction")
			+ "(\""
			+ suggested
			+ "\")", position);
	}

	static function notAField<T>(written:TypedExpr, act:String, isFilter:Bool, position:Position):T {
		final shown = switch written.expr {
			case TLocal(variable): variable.name;
			case TField(_, FStatic(_, field) | FInstance(_, _, field) | FAnon(field)): field.get().name;
			case _: "this expression";
		};
		return PluginErrors.NotHookReference.fail("`"
			+ act
			+ "` is called on `"
			+ shown
			+ "`, not on the static field that declares the hook, so its name is not known when the plugin is built",
			shown,
			"the field that `"
			+ (isFilter ? "Hook.declareFilter" : "Hook.declareAction")
			+ "` initializes, such as `Shop."
			+ (isFilter ? "badge" : "orderShipped")
			+ "`",
			position);
	}

	static function valueType(type:PluginHookValue):ComplexType {
		return switch type {
			case HookInt: macro :Int;
			case HookBool: macro :Bool;
			case _: macro :String;
		};
	}
}
#end
