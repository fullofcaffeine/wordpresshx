package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

/**
	Haxe 4.3.7 expands Math.isFinite and Math.isNaN to a call through
	js.Syntax.code. Only the inliner's purity marker still points at the
	original declaration. Match both that declaration and the whole call.
	A handwritten inline helper can produce the same call with its own marker.
**/
function numberTestInput(marker:MetadataEntry, body:TypedExpr):Null<TypedExpr> {
	if (marker.name != ":pure" || marker.params.length != 0) {
		return null;
	}
	return switch body.expr {
		case TCast(call, null): argument(marker, call);
		// Haxe can evaluate the argument into a temporary before the call.
		case TBlock([{expr: TVar(local, value)}, call]) if (value != null && !local.isStatic):
			final input = argument(marker, call);
			switch input == null ? null : input.expr {
				case TLocal(v) if (v.id == local.id): value;
				case _: null;
			}
		case _: null;
	};
}

private function argument(marker:MetadataEntry, call:TypedExpr):Null<TypedExpr> {
	return switch call.expr {
		case TCall({expr: TCall(callee, [{expr: TConst(TString(name))}])}, [input]) if (name == "isFinite" || name == "isNaN"):
			switch callee.expr {
				case TField({expr: TTypeExpr(TClassDecl(_))}, FStatic(owner, field))
					if (owner.get().module == "js.Syntax" && field.get().name == "code" && fromMath(marker, name)):
					input;
				case _: null;
			}
		case _: null;
	};
}

private function fromMath(marker:MetadataEntry, name:String):Bool {
	final source = Context.getPosInfos(marker.pos);
	final fields = switch Context.getType("Math") {
		case TInst(c, _) if (c.get().isExtern): c.get().statics.get();
		case _: return false;
	};
	for (field in fields) {
		if (field.name != name || !field.kind.match(FMethod(MethInline))) {
			continue;
		}
		for (entry in field.meta.extract(":pure")) {
			final pos = Context.getPosInfos(entry.pos);
			if (pos.file == source.file && pos.min == source.min && pos.max == source.max) {
				return true;
			}
		}
	}
	return false;
}

/**
	The JavaScript globals coerce objects to numbers, which can run user code.
	Accept numbers derived from literals and the callback's block data. An
	unchecked conversion or a parameter of a helper loses that proof.
**/
function blockNumber(input:TypedExpr, parameter:Null<Int>, values:Map<Int, Array<TypedExpr>>):Bool {
	final known:Map<Int, Bool> = [];
	function derived(value:TypedExpr):Bool {
		// Check every link. Assigning a value of unknown type to a Float
		// can leave no conversion node between the two locals.
		switch Context.follow(value.t) {
			case TAbstract(_.get() => {pack: [], name: "Int" | "Float"}, []):
			case TInst(_, _) | TAnonymous(_):
			case _:
				return false;
		}
		return switch value.expr {
			case TConst(TInt(_) | TFloat(_)): true;
			case TParenthesis(inner): derived(inner);
			case TField(receiver, FInstance(_, _, _) | FAnon(_)): derived(receiver);
			case TBinop(OpAdd | OpSub | OpMult | OpDiv | OpMod, left, right): derived(left) && derived(right);
			case TUnop(OpNeg, _, inner): derived(inner);
			case TLocal(v):
				if (!known.exists(v.id)) {
					known.set(v.id, false);
					final assigned = values.get(v.id);
					known.set(v.id, assigned != null && assigned.length == 1 && (v.id == parameter || derived(assigned[0])));
				}
				known.get(v.id);
			case _: false;
		};
	}
	return switch Context.follow(input.t) {
		case TAbstract(_.get() => {pack: [], name: "Int" | "Float"}, []): derived(input);
		case _: false;
	};
}
#end
