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
			case TVar(local, value) if (value != null && isRecordReference(value)):
				records.set(local.id, value);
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

/** Follow a local record of functions at the use, but still check calls that run in an initializer. */
private function isRecordReference(value:TypedExpr):Bool {
	return switch value.expr {
		case TObjectDecl(fields): Lambda.foreach(fields, field -> switch field.expr.expr {
				case TFunction(_) | TField(_, FStatic(_, _)) | TLocal(_): true;
				case _: isRecordReference(field.expr);
			});
		case TField(_, FStatic(_, _)) | TLocal(_): Context.follow(value.t).match(TAnonymous(_));
		case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isRecordReference(inner);
		case _: false;
	};
}
#end
