package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/** What a `for` loop goes over. **/
enum PhpForLoopSource {
	/** `start...end`: the numbers from the start up to, but not including, the end. **/
	OverRange(start:TypedExpr, end:TypedExpr);

	/** The elements of an array. **/
	OverList(list:TypedExpr);
}

/** `for (variable in source) body`. **/
typedef PhpForLoop = {
	final variable:TVar;
	final source:PhpForLoopSource;
	final body:TypedExpr;
}
#end

/**
	Recognizes a `for` loop over a range of Int or over an array, whether it
	is a statement or makes an array (see PhpStringComprehensionShape).

	The Haxe 4.3 typer has already turned the loop into one of these blocks,
	whose first locals it names with a backtick, which source code cannot
	write:

	```
	{
		var counter = start;
		var limit = end; // only when end is not a constant
		while (counter < limit) {
			var index = counter++;
			body;
		}
	}
	{
		var counter = 0;
		var copy = list; // only when list is not a local
		while (counter < copy.length) {
			var item = copy[counter];
			++counter;
			body;
		}
	}
	```

	CompilerInit turns off the typer's loop unrolling, which would replace a
	short loop over constants with copies of its body.
**/
class PhpForLoopShape {
	#if macro
	/** The name Haxe's typer gives each local it makes itself, which source code cannot write. **/
	public static inline final HAXE_LOCAL = "`";

	/** The loop, or null when the block is anything else. **/
	public static function analyze(expressions:Array<TypedExpr>):Null<PhpForLoop> {
		return switch (expressions.map(expression -> expression.expr)) {
			case [TVar(counter, start), TWhile(condition, body, true)] if (start != null && counter.name == HAXE_LOCAL):
				loop(counter, start, null, null, condition, body);
			case [TVar(counter, start), TVar(second, value), TWhile(condition, body, true)]
				if (start != null && value != null && counter.name == HAXE_LOCAL && second.name == HAXE_LOCAL):
				loop(counter, start, second, value, condition, body);
			case _: null;
		}
	}

	/** Whether a block is a loop the typer made: its own local, then a while loop. **/
	public static function isLoop(expressions:Array<TypedExpr>):Bool {
		return expressions.length > 1 && switch [expressions[0].expr, expressions[expressions.length - 1].expr] {
			case [TVar(variable, _), TWhile(_, _, _)]: variable.name == HAXE_LOCAL;
			case _: false;
		}}

	/** Whether evaluating a value calls code, which may print or call further code. **/
	public static function callsCode(value:TypedExpr):Bool {
		var calls = value.expr.match(TCall(_, _) | TNew(_, _, _));
		TypedExprTools.iter(value, child -> calls = calls || callsCode(child));
		return calls;
	}

	/** `second` is the typer's second local, the limit or the copy, and `value` its value. **/
	static function loop(counter:TVar, start:TypedExpr, second:Null<TVar>, value:Null<TypedExpr>, condition:TypedExpr, body:TypedExpr):Null<PhpForLoop> {
		final bound = switch (unwrap(condition).expr) {
			case TBinop(OpLt, {expr: TLocal(compared)}, right) if (compared.id == counter.id): right;
			case _: return null;
		}
		final statements = switch (unwrap(body).expr) {
			case TBlock(statements) if (statements.length > 0): statements;
			case _: return null;
		}
		final bodyAfter = (count:Int) -> {expr: TBlock(statements.slice(count)), pos: body.pos, t: body.t};
		return switch (statements[0].expr) {
			case TVar(index, {expr: TUnop(OpIncrement, true, {expr: TLocal(read)})}) if (read.id == counter.id):
				final end = switch (bound.expr) {
					case TLocal(limit) if (second != null && limit.id == second.id): value;
					case TConst(TInt(_)) if (second == null): bound;
					case _: null;
				}
				end == null ? null : {variable: index, source: OverRange(start, end), body: bodyAfter(1)};
			case TVar(item, {expr: TArray({expr: TLocal(read)}, {expr: TLocal(readAt)})})
				if (readAt.id == counter.id && start.expr.match(TConst(TInt(0))) && statements.length > 1 && isStep(statements[1], counter)):
				final array = measuredArray(bound);
				if (array == null || array.variable.id != read.id) {
					null;
				} else if (second == null) {
					// Without a copy, the loop reads the author's own local.
					{variable: item, source: OverList(array.expression), body: bodyAfter(2)};
				} else {
					value == null
					|| second.id != read.id ? null : {variable: item, source: OverList(value), body: bodyAfter(2)};
				}
			case _: null;
		}
	}

	/** `++counter`. **/
	static function isStep(statement:TypedExpr, counter:TVar):Bool {
		return switch (statement.expr) {
			case TUnop(OpIncrement, false, {expr: TLocal(changed)}): changed.id == counter.id;
			case _: false;
		}
	}

	/** The array in `array.length`, a local, or null for any other expression. **/
	static function measuredArray(bound:TypedExpr):Null<{variable:TVar, expression:TypedExpr}> {
		return switch (bound.expr) {
			case TField(array = {expr: TLocal(variable)}, FInstance(classRef, _, fieldRef))
				if (isArrayClass(classRef.get()) && fieldRef.get().name == "length"): {variable: variable, expression: array};
			case _: null;
		}
	}

	public static function isArrayClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "Array";
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): unwrap(inner);
			case _: expression;
		}
	}
	#end
}
