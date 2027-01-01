package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	Only a dynamic block has a render callback for the preview endpoint.
	Start at the static block's own edit view after typing, when its helpers
	have bodies. A dynamic view can share its class and even a record of
	callbacks with the static view.
**/
function check(edit:TypedExpr, block:String):Void {
	final visited = new Map<String, Bool>();
	final records = new Map<Int, TypedExpr>();

	// A recursive helper needs one visit. Different selections from the
	// same record, however, can lead to different helpers.
	function body(owner:Ref<ClassType>, field:Ref<ClassField>, selection:Array<String>):Null<TypedExpr> {
		final type = owner.get();
		final member = field.get();
		final key = type.module + ":" + type.name + "." + member.name + ":" + selection.join(".");
		if (visited.exists(key)) {
			return null;
		}
		visited.set(key, true);
		return member.expr();
	}

	function visit(expression:TypedExpr, selection:Array<String>):Void {
		switch expression.expr {
			case TField(_, FStatic(owner, field))
				if (owner.get().module == "wordpress.hx.gutenberg.block.ServerPreview"
					&& owner.get().name == "ServerPreview"
					&& field.get().name == "of"):
				Context.error('WPX6147: The edit view of the static block `${block}` uses `ServerPreview.of`, but the WordPress preview endpoint only renders dynamic blocks. Fix: Show the block\'s attributes in the edit view or register a dynamic block with a render function.',
					expression.pos);
			case TVar(local, value) if (value != null && Context.follow(local.t).match(TAnonymous(_))):
				records.set(local.id, value);
				checkInitializer(value, child -> visit(child, []));
				return;
			case TLocal(local) if (records.exists(local.id)):
				visit(records.get(local.id), selection);
				return;
			case TField(receiver, FAnon(field)):
				visit(receiver, [field.get().name].concat(selection));
				return;
			case TObjectDecl(fields) if (selection.length != 0):
				for (field in fields) {
					if (field.name == selection[0]) {
						visit(field.expr, selection.slice(1));
					} else {
						checkInitializer(field.expr, child -> visit(child, []));
					}
				}
				return;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				visit(inner, selection);
				return;
			case TField(_, FStatic(owner, field) | FInstance(owner, _, field) | FClosure({c: owner}, field)):
				final implementation = body(owner, field, selection);
				if (implementation != null) {
					visit(implementation, selection);
				}
			case TNew(owner, _, _):
				final constructor = owner.get().constructor;
				final implementation = constructor == null ? null : body(owner, constructor, []);
				if (implementation != null) {
					visit(implementation, []);
				}
			case _:
		}
		TypedExprTools.iter(expression, child -> visit(child, []));
	}
	visit(edit, []);
}

/**
	Constructing a record evaluates calls immediately, even in a field the
	view never reads. Storing a function does not run it. Follow those
	bodies only when the view uses the corresponding field.
**/
private function checkInitializer(value:TypedExpr, check:TypedExpr->Void):Void {
	switch value.expr {
		case TFunction(_) | TLocal(_) | TTypeExpr(_) | TConst(_):
		case TField(receiver, _):
			checkInitializer(receiver, check);
		case TObjectDecl(_) | TParenthesis(_) | TMeta(_, _) | TCast(_, _):
			TypedExprTools.iter(value, child -> checkInitializer(child, check));
		case _:
			check(value);
	}
}
#end
