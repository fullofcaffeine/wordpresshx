package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/** `for (index in start...end) body`. **/
typedef PhpRangeLoop = {
	final index:TVar;
	final start:TypedExpr;
	final end:TypedExpr;
	final body:TypedExpr;
}
#end

/**
	Recognizes a `for` loop over a range of Int.

	The Haxe 4.3 typer has already turned the loop into this block, whose
	first two locals it names with a backtick, which source code cannot write:

	```
	{
		var counter = start;
		var limit = end; // only when end is not a constant
		while (counter < limit) {
			var index = counter++;
			body;
		}
	}
	```

	CompilerInit turns off the typer's loop unrolling, which would replace a
	short loop over constants with copies of its body.
**/
class PhpRangeLoopShape {
	#if macro
	/** The loop, or null when the block is anything else. `haxeLocal` is the name the typer gives its own locals. **/
	public static function analyze(expressions:Array<TypedExpr>, haxeLocal:String):Null<PhpRangeLoop> {
		return switch (expressions.map(expression -> expression.expr)) {
			case [TVar(counter, start), TWhile(condition, body, true)] if (start != null && counter.name == haxeLocal):
				loop(counter, start, null, null, condition, body);
			case [TVar(counter, start), TVar(limit, end), TWhile(condition, body, true)]
				if (start != null && end != null && counter.name == haxeLocal && limit.name == haxeLocal):
				loop(counter, start, limit, end, condition, body);
			case _: null;
		}
	}

	/** Whether a block is a loop the typer made: its own local, then a while loop. **/
	public static function isLoop(expressions:Array<TypedExpr>, haxeLocal:String):Bool {
		return expressions.length > 1 && switch [expressions[0].expr, expressions[expressions.length - 1].expr] {
			case [TVar(variable, _), TWhile(_, _, _)]: variable.name == haxeLocal;
			case _: false;
		}}

	/** Whether evaluating a value calls code, which may print or call further code. **/
	public static function callsCode(value:TypedExpr):Bool {
		var calls = value.expr.match(TCall(_, _) | TNew(_, _, _));
		TypedExprTools.iter(value, child -> calls = calls || callsCode(child));
		return calls;
	}

	static function loop(counter:TVar, start:TypedExpr, limit:Null<TVar>, end:Null<TypedExpr>, condition:TypedExpr, body:TypedExpr):Null<PhpRangeLoop> {
		final constantEnd = switch (unwrap(condition).expr) {
			case TBinop(OpLt, {expr: TLocal(left)}, right) if (left.id == counter.id):
				switch (right.expr) {
					case TLocal(read) if (limit != null && read.id == limit.id): end;
					case TConst(TInt(_)) if (limit == null): right;
					case _: null;
				}
			case _: null;
		}
		return constantEnd == null ? null : switch (body.expr) {
			case TBlock(statements) if (statements.length > 0):
				switch (statements[0].expr) {
					case TVar(index, {expr: TUnop(OpIncrement, true, {expr: TLocal(read)})}) if (read.id == counter.id):
						{
							index: index,
							start: start,
							end: constantEnd,
							body: {expr: TBlock(statements.slice(1)), pos: body.pos, t: body.t}
						};
					case _: null;
				}
			case _: null;
		}
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): unwrap(inner);
			case _: expression;
		}
	}
	#end
}
