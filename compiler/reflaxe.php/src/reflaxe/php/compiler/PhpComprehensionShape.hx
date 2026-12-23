package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.php.compiler.PhpForLoopShape.PhpForLoop;
import reflaxe.php.compiler.PhpForLoopShape.PhpForLoopSource;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordType;

/** Code that a comprehension runs for each number or element. **/
typedef PhpComprehensionStep = {
	/** The number or element. **/
	final variable:TVar;

	final value:TypedExpr;

	/** Locals of the enclosing code that the value reads, ordered by name. **/
	final captures:Array<TVar>;
}

typedef PhpComprehensionPlan = {
	/** The range of Int or the array the comprehension goes over. **/
	final source:PhpForLoopSource;

	/** The condition of an `if`, which leaves out the elements for which it is false; null without one. **/
	final test:Null<PhpComprehensionStep>;

	/** The element made for each of the others. **/
	final element:PhpComprehensionStep;
}
#end

/**
	Recognizes an array comprehension `[for (name in values) text]` that goes
	over a range of Int or an array, and makes one element for each step, or
	leaves some out: `[for (name in names) if (name != "") name]`.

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

	This class accepts exactly that tree, so a hand-written loop is not
	mistaken for one.

	`names.map(name -> ...)` and `names.filter(name -> ...)` are such blocks,
	too. Haxe inlines both methods, and calls the function literal with the
	loop's variable. The step then has the parameter of the literal as its
	variable, which is the name the author gave it.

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
			case TBlock([{expr: TVar(_, list)}, made]) if (list != null
				&& PhpHaxeTypes.listElement(list.t) != null): isComprehension(made);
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
			// `names.slice(1).map(...)`: Haxe keeps the list that the inlined method is called on in a local.
			case TBlock([{expr: TVar(kept, list)}, made]) if (list != null && isComprehension(made)):
				final plan = analyze(made);
				final goesOverKept = plan != null && switch (plan.source) {
					case OverList(source): isLocal(source, kept);
					case OverRange(_, _): false;
				} plan == null
				|| !goesOverKept
				|| reads(plan.element, kept)
				|| (plan.test != null && reads(plan.test, kept)) ? null : {source: OverList(list), test: plan.test, element: plan.element};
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
		final only = switch (loop.body.expr) {
			case TBlock([only]): unwrap(only);
			case _: return null;
		}
		return switch (only.expr) {
			case TIf(condition, added, null):
				final test = step(condition, loop.variable);
				test == null ? null : withElement(loop, result, added, test);
			case _: withElement(loop, result, only, null);
		}
	}

	static function withElement(loop:PhpForLoop, result:TVar, added:TypedExpr, test:Null<PhpComprehensionStep>):Null<PhpComprehensionPlan> {
		// Haxe keeps the parentheses of `[for (x in xs) (text)]` around the push.
		return switch (unwrapBlock(added).expr) {
			case TCall({expr: TField({expr: TLocal(target)}, FInstance(classRef, _, fieldRef))}, [element])
				if (target.id == result.id && PhpForLoopShape.isArrayClass(classRef.get()) && fieldRef.get().name == "push"):
				final made = step(element, loop.variable);
				made == null ? null : {source: loop.source, test: test, element: made};
			case _: null;
		}
	}

	/** One value for each element, given as an expression or by a function literal that is called with the element. **/
	static function step(value:TypedExpr, variable:TVar):Null<PhpComprehensionStep> {
		final literal = PhpFunctionShape.calledLiteral(value);
		if (literal != null && isLocal(literal.argument, variable)) {
			return step(literal.result, literal.parameter);
		}
		if (literal == null && unwrap(value).expr.match(TCall({expr: TFunction(_)}, _))) {
			return null;
		}
		final captures = bodyCaptures(value, variable);
		return captures == null ? null : {variable: variable, value: value, captures: captures};
	}

	static function reads(step:PhpComprehensionStep, variable:TVar):Bool {
		return Lambda.exists(step.captures, capture -> capture.id == variable.id);
	}

	public static function isLocal(value:TypedExpr, variable:TVar):Bool {
		return switch (unwrap(value).expr) {
			case TLocal(read): read.id == variable.id;
			case _: false;
		}
	}

	static function bodyCaptures(body:TypedExpr, variable:TVar):Null<Array<TVar>> {
		return capturesOf(body, [variable]);
	}

	/** The locals of the enclosing code that `body` reads, or null when it reads one that a PHP closure cannot copy. `parameters` are its own. **/
	public static function capturesOf(body:TypedExpr, parameters:Array<TVar>):Null<Array<TVar>> {
		final declared:Map<Int, Bool> = [for (parameter in parameters) parameter.id => true];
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
			// The literal of a map or filter inside this one.
			case TCall({expr: TFunction({args: [{v: parameter, value: null}], expr: body})}, [argument]): declared.set(parameter.id,
					true); visit(argument, declared, captures) && visit(body, declared, captures);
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

	static function unwrapBlock(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TBlock([inner]): unwrapBlock(inner);
			case _: expression;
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
