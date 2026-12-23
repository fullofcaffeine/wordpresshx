package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.php.compiler.PhpForLoopShape.PhpForLoop;
import reflaxe.php.compiler.PhpForLoopShape.PhpForLoopSource;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordType;

typedef PhpComprehensionPlan = {
	/** The comprehension's variable, bound to each number or element in turn. **/
	final variable:TVar;

	/** The range of Int or the array the comprehension goes over. **/
	final source:PhpForLoopSource;

	/** The element made for each of them. **/
	final body:TypedExpr;

	/** Locals of the enclosing code that the body reads, ordered by name. **/
	final captures:Array<TVar>;
}
#end

/**
	Recognizes an array comprehension `[for (name in values) text]` that goes
	over a range of Int or an array, and makes one element for each step.

	The Haxe 4.3 typer has already turned the comprehension into this block,
	whose result it names with a backtick, which source code cannot write:

	```
	{
		var result = [];
		for (name in values) // itself a block, see PhpForLoopShape
			result.push(text);
		result;
	}
	```

	This class accepts exactly that tree, so a hand-written loop or a guard
	(`[for (x in xs) if (c) x]`) is not mistaken for one.

	The body is an expression, and no admitted expression in a loop assigns a
	local (PhpTypedAstLowerer refuses `++` there) or changes an array. Each
	local the body reads therefore keeps one value for the whole loop, so a
	PHP closure may copy it, and Haxe's loop, which reads the array on each
	step, sees the same elements as one pass over it. Only String, Bool, Int,
	Array<String>, Array<Int>, record, and list-of-records locals may be read;
	`this` and function expressions are rejected. The arrays and records among
	them are PHP arrays, which no expression changes, so the closure's copy is
	exact.
**/
class PhpComprehensionShape {
	#if macro
	/** Whether a block is a comprehension, even one that `analyze` does not accept. **/
	public static function isComprehension(expression:TypedExpr):Bool {
		return switch (unwrap(expression).expr) {
			case TBlock(statements) if (statements.length > 1):
				switch [statements[0].expr, unwrap(statements[statements.length - 1]).expr] {
					case [TVar(result, {expr: TArrayDecl([])}), TLocal(returned)]: result.name == PhpForLoopShape.HAXE_LOCAL && returned.id == result.id;
					case _: false;
				}
			case _: false;
		}
	}

	public static function analyze(expression:TypedExpr):Null<PhpComprehensionPlan> {
		return switch (unwrap(expression).expr) {
			case TBlock([
				{expr: TVar(result, {expr: TArrayDecl([])})},
				{expr: TBlock(statements)},
				{expr: TLocal(returned)}
			]) if (result.name == PhpForLoopShape.HAXE_LOCAL && returned.id == result.id):
				final loop = PhpForLoopShape.analyze(statements);
				loop == null ? null : analyzeLoop(loop, result);
			case _: null;
		}
	}

	static function analyzeLoop(loop:PhpForLoop, result:TVar):Null<PhpComprehensionPlan> {
		final step = switch (loop.body.expr) {
			case TBlock([only]): unwrap(only);
			case _: return null;
		}
		// Haxe keeps the parentheses of `[for (x in xs) (text)]` around the push.
		return switch (step.expr) {
			case TCall({expr: TField({expr: TLocal(target)}, FInstance(classRef, _, fieldRef))}, [element])
				if (target.id == result.id && PhpForLoopShape.isArrayClass(classRef.get()) && fieldRef.get().name == "push"):
				final captures = bodyCaptures(element, loop.variable);
				captures == null ? null : {
					variable: loop.variable,
					source: loop.source,
					body: element,
					captures: captures
				};
			case _: null;
		}
	}

	/** The locals of the enclosing code that `body` reads, or null when it reads one this slice cannot copy. **/
	static function bodyCaptures(body:TypedExpr, variable:TVar):Null<Array<TVar>> {
		final declared:Map<Int, Bool> = [variable.id => true];
		final captures:Map<Int, TVar> = [];
		if (!visit(body, declared, captures)) {
			return null;
		}
		final ordered = [for (capture in captures) capture];
		ordered.sort(compareVariables);
		return ordered;
	}

	static function visit(expression:TypedExpr, declared:Map<Int, Bool>, captures:Map<Int, TVar>):Bool {
		return switch (expression.expr) {
			case TFunction(_) | TConst(TThis): false;
			case TVar(variable, initialValue):
				final initialValid = initialValue == null || visit(initialValue, declared, captures);
				declared.set(variable.id, true);
				initialValid;
			case TLocal(local):
				if (declared.exists(local.id)) {
					true;
				} else if (local.name == PhpForLoopShape.HAXE_LOCAL) {
					// A local of the typer's own is not a PHP variable to copy.
					false;
				} else {
					switch (PhpHaxeTypes.classify(local.t)) {
						case HaxeString | HaxeBool | HaxeInt | HaxeStringArray | HaxeIntArray:
							captures.set(local.id, local);
							true;
						case HaxeOtherType if (PhpHaxeTypes.record(local.t).match(Record(_)) || PhpHaxeTypes.isRecordList(local.t)):
							captures.set(local.id, local);
							true;
						case _: false;
					}
				}
			case _:
				var valid = true;
				TypedExprTools.iter(expression, child -> {
					if (valid && !visit(child, declared, captures)) {
						valid = false;
					}
				});
				valid;
		}
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): unwrap(inner);
			case _: expression;
		}
	}

	static function compareVariables(left:TVar, right:TVar):Int {
		return left.name < right.name ? -1 : left.name > right.name ? 1 : left.id - right.id;
	}
	#end
}
