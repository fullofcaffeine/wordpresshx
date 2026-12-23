package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;

using haxe.macro.TypeTools;

/** `left ?? right`. **/
typedef PhpCoalesce = {
	final left:TypedExpr;
	final right:TypedExpr;
}
#end

/** Reads back two small shapes that Haxe's typer makes from an expression of the author. **/
class PhpFunctionShape {
	#if macro
	/**
		The one value a function gives, or null when its body does more than
		choose it. `if (a < b) return -1; return 1;` counts as
		`return a < b ? -1 : 1;`, and
		`if (a < b) return -1; else if (a > b) return 1; return 0;` as
		`return a < b ? -1 : a > b ? 1 : 0;`.
	**/
	public static function result(body:TypedExpr):Null<TypedExpr> {
		return resultOf([body]);
	}

	static function resultOf(statements:Array<TypedExpr>):Null<TypedExpr> {
		if (statements.length == 0) {
			return null;
		}
		final first = statements[0];
		final rest = statements.slice(1);
		return switch (first.expr) {
			// Haxe writes `name -> { return name; }` as a return of the block.
			case TReturn(value): value != null && hasReturn(value) ? resultOf([value]) : value;
			case TMeta(_, inner): resultOf([inner].concat(rest));
			case TBlock(inner): resultOf(inner.concat(rest));
			// Code after the `if` runs when a branch does not return. Only one of them may
			// reach it, so that it is never written twice.
			case TIf(condition, thenBranch, elseBranch) if (returns(thenBranch) || (elseBranch != null && returns(elseBranch))): final chosen = resultOf([thenBranch].concat(rest)); final other = resultOf((elseBranch == null ? [] : [elseBranch])
					.concat(rest)); chosen == null || other == null ? null : {
					expr: TIf(condition, chosen, other),
					pos: first.pos,
					t: chosen.t
				};
			case _: null;
		}
	}

	/** Whether every way through a statement ends in a `return`. **/
	static function returns(statement:TypedExpr):Bool {
		return switch (statement.expr) {
			case TReturn(_): true;
			case TMeta(_, inner): returns(inner);
			case TBlock(statements): Lambda.exists(statements, returns);
			case TIf(_, thenBranch, elseBranch): elseBranch != null && returns(thenBranch) && returns(elseBranch);
			case _: false;
		}
	}

	static function hasReturn(code:TypedExpr):Bool {
		return switch (code.expr) {
			case TReturn(_): true;
			case TFunction(_): false;
			case _:
				var found = false;
				haxe.macro.TypedExprTools.iter(code, child -> found = found || hasReturn(child));
				found;
		}
	}

	/**
		The value of a function literal that is called where it is written, and
		its parameter. Haxe writes `names.map(name -> name + "!")` as a loop
		that calls the literal with each element.
	**/
	public static function calledLiteral(value:TypedExpr):Null<{parameter:TVar, argument:TypedExpr, result:TypedExpr}> {
		return switch (unwrap(value).expr) {
			case TCall({expr: TFunction({args: [{v: parameter, value: null}], expr: body})}, [argument]):
				final given = result(body);
				given == null ? null : {parameter: parameter, argument: argument, result: given};
			case _: null;
		}
	}

	/**
		`left ?? right`, which Haxe 4.3 types as
		`{ var tmp = left; if (tmp != null) tmp else right; }`, or null for any
		other expression. A block that an author writes so means the same.
	**/
	public static function coalesce(value:TypedExpr):Null<PhpCoalesce> {
		return switch (unwrap(value).expr) {
			case TBlock([{expr: TVar(kept, left)}, choice]) if (left != null):
				switch (unwrap(choice).expr) {
					case TIf(condition, chosen, right) if (right != null && isLocal(chosen, kept)):
						switch (unwrap(condition).expr) {
							case TBinop(OpNotEq, compared, {expr: TConst(TNull)}) if (isLocal(compared, kept)):
								{left: single(left), right: single(right)};
							case _: null;
						}
					case _: null;
				}
			case _: null;
		}
	}

	/**
		`StringTools.contains(name(), part())` as the comparison
		`name().indexOf(part()) != -1`. Haxe inlines the function, and keeps
		each value that is more than a local or a constant in a local first.
		Null for any other expression.
	**/
	public static function inlinedContains(value:TypedExpr):Null<TypedExpr> {
		final statements = switch (unwrap(value).expr) {
			case TBlock(statements) if (statements.length == 2 || statements.length == 3): statements;
			case _: return null;
		}
		final kept:Array<{variable:TVar, value:TypedExpr}> = [];
		for (statement in statements.slice(0, statements.length - 1)) {
			switch (statement.expr) {
				case TVar(variable, given) if (given != null):
					kept.push({variable: variable, value: given});
				case _:
					return null;
			}
		}
		final compared = statements[statements.length - 1];
		return switch (compared.expr) {
			case TBinop(OpNotEq, found = {
				expr: TCall(method = {
					expr: TField(text, access = FInstance(_.get() => {pack: [], name: "String"}, _, _.get() => {name: "indexOf"}))
				}, [part])
			}, limit):
				// The values must stay in this order, and nothing else may read their locals.
				final values:Array<TypedExpr> = [];
				for (read in [text, part]) {
					switch (read.expr) {
						case TLocal(variable) if (kept.length > 0 && kept[0].variable.id == variable.id):
							values.push(kept.shift().value);
						case TLocal(_) | TConst(_):
							values.push(read);
						case _:
							return null;
					}
				}
				if (kept.length > 0
					|| Lambda.exists(statements.slice(1), statement -> statement != compared && reads(statement, statements[0]))) {
					return null;
				}
				final call:TypedExpr = {expr: TCall({expr: TField(values[0], access), pos: method.pos, t: method.t}, [values[1]]), pos: found.pos, t: found.t};
				{expr: TBinop(OpNotEq, call, limit), pos: compared.pos, t: compared.t};
			case _: null;
		}
	}

	/** Whether a block that Haxe's typer made keeps a function in a local, or calls a literal: an inlined `map` or `filter`. **/
	public static function hasFunctionValue(block:TypedExpr):Bool {
		return switch (block.expr) {
			case TVar(_, {expr: TFunction(_) | TField(_, _), t: _.follow() => TFun(_, _)}): true;
			case TCall({expr: TFunction(_)}, _): true;
			case _:
				var found = false;
				haxe.macro.TypedExprTools.iter(block, child -> found = found || hasFunctionValue(child));
				found;
		}
	}

	/** Whether code reads the local that `declaration` declares. **/
	static function reads(code:TypedExpr, declaration:TypedExpr):Bool {
		return switch [code.expr, declaration.expr] {
			case [TLocal(read), TVar(declared, _)]: read.id == declared.id;
			case _:
				var found = false;
				haxe.macro.TypedExprTools.iter(code, child -> found = found || reads(child, declaration));
				found;
		}
	}

	static function isLocal(value:TypedExpr, variable:TVar):Bool {
		return switch (single(value).expr) {
			case TLocal(read): read.id == variable.id;
			case _: false;
		}
	}

	static function single(value:TypedExpr):TypedExpr {
		return switch (value.expr) {
			case TBlock([inner]): single(inner);
			case _: value;
		}
	}

	static function unwrap(value:TypedExpr):TypedExpr {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TBlock([inner]): unwrap(inner);
			case _: value;
		}
	}
	#end
}
