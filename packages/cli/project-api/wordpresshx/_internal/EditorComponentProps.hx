package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;

using haxe.macro.TypeTools;
using haxe.macro.TypedExprTools;

/**
 * In Haxe, an optional field can be absent or null. For a WordPress
 * component like Button, supplying disabled means supplying a Bool.
 * By the time an object reaches a spread only its declared type remains.
 * Keep the receiving type at the call or assignment that builds it.
 */
private function componentFields(type:Null<Type>):Null<Array<ClassField>> {
	return switch type {
		case TType(_.get() => {pack: ["wordpress", "hx", "gutenberg", "components"], meta: meta}, _) if (meta.has(":ts.type")):
			switch Context.follow(type) {
				case TAnonymous(fields): fields.get().fields;
				case _: null;
			}
		case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]):
			componentFields(inner);
		case TType(_, _):
			componentFields(Context.follow(type, true));
		case TLazy(resolve):
			componentFields(resolve());
		case TMono(ref):
			componentFields(ref.get());
		case _:
			null;
	}
}

/** The declared type when the caller actually supplies an optional prop. */
private function suppliedType(field:ClassField):Null<Type> {
	if (!field.meta.has(":optional") || field.name == "ref" || field.name == "key") {
		return null;
	}
	final type = switch field.type {
		case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): inner;
		case other: other;
	};
	// ReactNode itself allows null, including when it is supplied.
	return NullCopies.isNullable(type) ? null : type;
}

/**
 * In the copy only, show Haxe a supplied value as (value : T) at the
 * original position. Haxe decides whether a guard has excluded null.
 * Omission, React nodes, refs and unrelated Haxe records stay untouched.
 */
function checked(body:TypedExpr, initial:Null<Type>):Null<TypedExpr> {
	// HXX already has checks in the typed tree. Seeing one matters for
	// rest arguments, but only a rewrite needs a copy of the function.
	var propSites = 0;
	var changed = false;
	function walk(e:TypedExpr, expected:Null<Type>, returns:Null<Type>):TypedExpr {
		function same(expr:TypedExprDef):TypedExpr {
			return {expr: expr, pos: e.pos, t: e.t};
		}
		function visit(inner:TypedExpr):TypedExpr {
			return walk(inner, null, returns);
		}
		function result(inner:TypedExpr):TypedExpr {
			return walk(inner, expected, returns);
		}
		function arguments(signature:Null<Type>, values:Array<TypedExpr>):Array<TypedExpr> {
			return switch signature == null ? null : Context.follow(signature) {
				case TFun(args, _):
					// Haxe keeps a single Rest<T> parameter in the signature but
					// gives each supplied value its own slot in the typed call.
					final last = args.length > 0 && values.length >= args.length ? Context.follow(args[args.length - 1].t) : null;
					final rest = switch last {
						case TAbstract(_.get() => {pack: ["haxe"], name: "Rest"}, [element]): element;
						case _: null;
					};
					final fixed = rest == null ? args.length : args.length - 1;
					final checked = [];
					var needsSpread = false;
					for (i => value in values) {
						final before = propSites;
						checked.push(walk(value, i < fixed ? args[i].t : rest, returns));
						// Haxe 4.3.7 stops checking after the last parameter.
						// Later arguments can contain a nested component call
						// even when the outer helper takes ordinary values.
						if (i >= args.length && propSites > before) {
							needsSpread = true;
						}
					}
					if (rest != null && needsSpread) {
						// Keep every prop check in reach as one spread in the copy.
						final pos = values[fixed].pos;
						final items = checked.splice(fixed, values.length - fixed);
						final array:TypedExpr = {expr: TArrayDecl(items), t: last.followWithAbstracts(), pos: pos};
						checked.push({expr: TUnop(OpSpread, false, array), t: last, pos: pos});
						changed = true;
					}
					checked;
				case _:
					values.map(visit);
			}
		}
		return switch e.expr {
			case TVar(local, value) if (value != null):
				same(TVar(local, walk(value, local.t, returns)));
			case TBinop(OpAssign, target, value):
				same(TBinop(OpAssign, visit(target), walk(value, target.t, returns)));
			case TCall(target, values):
				// BrowserHxxLowerer places named and inline prop checks
				// inside the arguments of these JSX markers.
				if (target.expr.match(TField(_, FStatic(_.get() => {module: "genes.react.internal.Jsx"}, _)))) {
					propSites++;
				}
				same(TCall(visit(target), arguments(target.t, values)));
			case TNew(owner, params, values):
				final type = owner.get();
				final signature = type.constructor == null ? null : type.constructor.get().type.applyTypeParameters(type.params, params);
				same(TNew(owner, params, arguments(signature, values)));
			case TArrayDecl(values):
				switch Context.follow(e.t) {
					case TInst(_.get() => {pack: [], name: "Array"}, [element]):
						same(TArrayDecl([for (value in values) walk(value, element, returns)]));
					case _:
						e.map(visit);
				}
			case TFunction(fn):
				same(TFunction({args: fn.args, t: fn.t, expr: walk(fn.expr, null, fn.t)}));
			case TReturn(value) if (value != null):
				same(TReturn(walk(value, returns, returns)));
			case TParenthesis(_) | TMeta(_, _):
				e.map(result);
			case TCast(value, null):
				same(TCast(walk(value, e.t, returns), null));
			case TBlock(lines) if (expected != null):
				same(TBlock([for (i => line in lines) i == lines.length - 1 ? result(line) : visit(line)]));
			case TIf(test, yes, no) if (expected != null):
				same(TIf(visit(test), result(yes), no == null ? null : result(no)));
			case TTry(_, _) if (expected != null):
				e.map(result);
			case TSwitch(subject, cases, fallback) if (expected != null):
				same(TSwitch(visit(subject), [for (branch in cases) {values: branch.values, expr: result(branch.expr)}],
					fallback == null ? null : result(fallback)));
			case TObjectDecl(entries):
				final props = componentFields(expected);
				// When Haxe inlines a helper, the argument may now be a field
				// of a larger object. Follow its type without relying on its name.
				final fields = props ?? switch Context.follow(e.t) {
					case TAnonymous(ref): ref.get().fields;
					case _: [];
				};
				same(TObjectDecl([
					for (entry in entries) {
						final field = Lambda.find(fields, f -> f.name == entry.name);
						final value = walk(entry.expr, field?.type, returns);
						final type = props == null || field == null ? null : suppliedType(field);
						final checked = if (type != null && NullCopies.mayBeNull(value)) {
							// Haxe types (value : T) as TCast with the supplied type.
							// Only null safety reads this copy. No conversion reaches JS.
							propSites++;
							changed = true;
							{expr: TCast(value, null), pos: value.pos, t: type};
						} else {
							value;
						}
						{name: entry.name, expr: checked};
					}
				]));
			case _:
				e.map(visit);
		}
	}
	final copy = walk(body, initial, null);
	return changed ? copy : null;
}
#end
