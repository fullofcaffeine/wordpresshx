package contracts;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.TypeTools;
#end

/**
	Prints one row per public field of `wordpresshx.CoreHooks`, after the
	checks that a registration of that field gets: a generated field passes
	every rule of `Hook.declareAction` and `Hook.declareFilter`, and is the
	field that a declaration of its hook is refused with; an alias resolves to
	the reviewed field of `Hooks`. One field that breaks a rule fails this
	compile at the field.
**/
final class PrintCoreContracts {
	static function main():Void {
		final printed:Array<String> = rows();
		for (row in printed) {
			Sys.println(row);
		}
	}

	static macro function rows():ExprOf<Array<String>> {
		// The static fields of the abstract `CoreHooks` are its implementation class's.
		final implementation = switch Context.getType("wordpresshx.CoreHooks") {
			case TAbstract(reference, _): reference.get().impl;
			case _: null;
		};
		final core = implementation == null ? Context.fatalError("wordpresshx.CoreHooks is not an abstract with static fields",
			Context.currentPos()) : implementation.get();
		final rows:Array<String> = [];
		for (field in core.statics.get()) {
			if (!field.isPublic) {
				continue;
			}
			final name = field.name;
			final reference:Expr = macro wordpresshx.CoreHooks.$name;
			final contract = @:privateAccess wordpresshx.WordPress.hookContract(reference, false, "CoreHooks." + field.name);
			// A declaration of the hook must find this field, or it would not be refused.
			final found = @:privateAccess wordpresshx.WordPress.coreHook(contract.name);
			if (contract.declaration != null && (found == null || found.field != field.name || found.isFilter != contract.isFilter)) {
				Context.fatalError("Hook.declareAction and Hook.declareFilter do not find CoreHooks."
					+ field.name
					+ " for `"
					+ contract.name
					+ "`", field.pos);
			}
			final arguments = [
				for (argument in contract.arguments)
					argument.name + ":" + StringTools.replace(TypeTools.toString(argument.t), "wordpresshx.api.", "")
			];
			rows.push(field.name + " " + contract.name + " " + (contract.isFilter ? "filter" : "action") + " (" + arguments.join(", ") + ") "
				+ TypeTools.toString(contract.result) + (contract.declaration == null ? " reviewed" : ""));
		}
		return macro $v{rows};
	}
}
