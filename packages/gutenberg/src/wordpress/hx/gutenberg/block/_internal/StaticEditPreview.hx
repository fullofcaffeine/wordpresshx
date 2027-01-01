package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/** How the caller uses an expression. Evaluating a record runs its calls but does not invoke its callbacks. */
private enum Use {
	Evaluate;
	Read;
	Select(name:String, use:Use);
	Call(result:Use);
}

/**
	Only a dynamic block has a render callback for the preview endpoint.
	Start at the static block's own edit view after typing, when its helpers
	have bodies. A dynamic view can share its class and even a record of
	callbacks with the static view.
**/
function check(edit:TypedExpr, block:String):Void {
	final visited = new Map<String, Bool>();
	final records = new Map<Int, TypedExpr>();

	// A recursive helper needs one visit per use. Two calls can select
	// different callbacks from the same returned record.
	function body(owner:Ref<ClassType>, field:Ref<ClassField>, use:Use):Null<TypedExpr> {
		final type = owner.get();
		final member = field.get();
		final key = type.module + ":" + type.name + "." + member.name + ":" + Std.string(use);
		if (visited.exists(key)) {
			return null;
		}
		visited.set(key, true);
		return member.expr();
	}

	// A call always evaluates its body. Only its return expressions inherit
	// the caller's selection, including through another helper call.
	function visit(expression:TypedExpr, use:Use, result:Use):Void {
		switch expression.expr {
			case TField(_, FStatic(owner, field))
				if (use != Evaluate
					&& owner.get().module == "wordpress.hx.gutenberg.block.ServerPreview"
					&& owner.get().name == "ServerPreview"
					&& field.get().name == "of"):
				Context.error('WPX6147: The edit view of the static block `${block}` uses `ServerPreview.of`, but the WordPress preview endpoint only renders dynamic blocks. Fix: Show the block\'s attributes in the edit view or register a dynamic block with a render function.',
					expression.pos);
			case TCall(callee, arguments):
				visit(callee, Call(use), result);
				for (argument in arguments) {
					visit(argument, Read, result);
				}
			case TFunction(fn):
				switch use {
					case Evaluate:
					case Call(returned): visit(fn.expr, Read, returned);
					case _: visit(fn.expr, Read, Read);
				}
			case TReturn(value) if (value != null):
				visit(value, result, result);
			case TVar(local, value) if (value != null && Context.follow(local.t).match(TAnonymous(_))):
				records.set(local.id, value);
				visit(value, Evaluate, result);
			case TLocal(local) if (use != Evaluate && records.exists(local.id)):
				visit(records.get(local.id), use, result);
			case TField(receiver, FAnon(field)):
				visit(receiver, Select(field.get().name, use), result);
			case TObjectDecl(fields):
				for (field in fields) {
					final memberUse = switch use {
						case Select(name, next): name == field.name ? next : Evaluate;
						case _: use;
					};
					visit(field.expr, memberUse, result);
				}
			case TIf(condition, yes, no):
				visit(condition, Read, result);
				visit(yes, use, result);
				if (no != null) {
					visit(no, use, result);
				}
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				visit(inner, use, result);
			case TField(receiver, FStatic(owner, field) | FInstance(owner, _, field) | FClosure({c: owner}, field)):
				visit(receiver, Read, result);
				final implementation = body(owner, field, use);
				if (implementation != null) {
					visit(implementation, use, Read);
				}
			case TNew(owner, _, _):
				final constructor = owner.get().constructor;
				final implementation = constructor == null ? null : body(owner, constructor, Call(Evaluate));
				if (implementation != null) {
					visit(implementation, Call(Evaluate), Read);
				}
				TypedExprTools.iter(expression, child -> visit(child, Read, result));
			case _:
				TypedExprTools.iter(expression, child -> visit(child, Read, result));
		}
	}
	visit(edit, Call(Read), Read);
}
#end
