package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;

/**
	The list locals that surely have no second name at one place in a method,
	by local id, or null for a place that no run reaches.
**/
private typedef OwnLists = Null<Map<Int, Bool>>;
#end

/**
	Refuses a change of a list that may have a second name.

	In Haxe two names can hold one array, and a change through one shows under
	the other. PHP copies an array when it gets a second name. The two differ
	only when such a list changes afterwards, so this allows a change only of
	a list that has no other name.

	A method owns a list from where it gives a new one to a local: an array
	literal, a comprehension, a function of Haxe that makes a list, such as
	`copy()` or `slice()` (see `makesList`), or the result of a method that
	was given no list with a name. It stops owning it
	where the local's value goes to another local, directly or through a method
	that returns a list and could return the one it was given. A parameter is
	never owned, because the caller has a name for it.

	Nothing else can keep a list: fields of objects and records hold no lists,
	closures read none, and a method that returns no list has no place to put
	one it was given. After `return` the method changes nothing any more.
	**Code that admits a list in a field, in a record, in another list or in a
	closure must add that place to `aliases`.**
**/
class PhpListSharing {
	#if macro
	/** What a `break` and a `continue` of the loop around the code carry on with. **/
	var atBreak:OwnLists = null;

	var atContinue:OwnLists = null;

	function new() {}

	/** Checks the body of one method. **/
	public static function check(body:TypedExpr):Void {
		new PhpListSharing().after(body, []);
	}

	/** The list local that `code` itself changes, not one that changes in a part of it. **/
	public static function changedList(code:TypedExpr):Null<TVar> {
		final reordered = PhpStandardLibrary.reorders(code);
		if (reordered != null) {
			return localOf(reordered.list);
		}
		return switch (code.expr) {
			case TCall({expr: TField(list, FInstance(classRef, _, fieldRef))}, _)
				if (PhpForLoopShape.isArrayClass(classRef.get()) && ["push", "pop"].contains(fieldRef.get().name)):
				localOf(list);
			case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
				switch (withoutParentheses(target).expr) {
					case TArray(list, _): localOf(list);
					case _: null;
				}
			case _: null;
		}
	}

	/** Whether a call is `list.copy()`. **/
	public static function isCopy(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FInstance(classRef, _, fieldRef)): PhpForLoopShape.isArrayClass(classRef.get()) && fieldRef.get().name == "copy";
			case _: false;
		}
	}

	/**
		Whether a call is a method of Array that makes a new list each time,
		also when it has the same elements. (`map` and `filter` are not here:
		Haxe inlines them, so they are comprehensions.) The elements are never
		lists, so the new list shares nothing with the old one.
	**/
	static function makesList(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FInstance(classRef, _, fieldRef)): PhpForLoopShape.isArrayClass(classRef.get()) && ["copy", "concat", "slice"].contains(fieldRef.get()
					.name);
			case _: false;
		}
	}

	/** The lists owned after `code` runs, when it starts with those in `own`. **/
	function after(code:TypedExpr, own:OwnLists):OwnLists {
		if (own == null) {
			return null;
		}
		switch (code.expr) {
			case TVar(variable, value) if (value != null && isList(variable.t)):
				return given(variable, value, after(value, own));
			case TBinop(OpAssign, target, value) if (isList(target.t) && localOf(target) != null):
				return given(localOf(target), value, after(value, own));
			case TBinop(OpBoolAnd | OpBoolOr, left, right):
				final first = after(left, own);
				return both(first, after(right, first));
			case TReturn(value):
				if (value != null) {
					after(value, own);
				}
				return null;
			case TThrow(value):
				after(value, own);
				return null;
			case TBreak:
				atBreak = both(atBreak, own);
				return null;
			case TContinue:
				atContinue = both(atContinue, own);
				return null;
			case TIf(condition, thenBranch, elseBranch):
				final before = after(condition, own);
				return both(after(thenBranch, before), elseBranch == null ? before : after(elseBranch, before));
			case TSwitch(subject, cases, defaultBody):
				final before = after(subject, own);
				var result = defaultBody == null ? before : after(defaultBody, before);
				for (branch in cases) {
					result = both(result, after(branch.expr, before));
				}
				return result;
			case TWhile(condition, body, checkedFirst):
				return afterLoop(condition, body, checkedFirst, own);
			case TTry(body, catches):
				// The body may have stopped anywhere, so a handler has only the lists that no part of it can take away.
				final atThrow = without(own, givenIn(body));
				var result = after(body, own);
				for (handler in catches) {
					result = both(result, after(handler.expr, atThrow));
				}
				return result;
			// The function literal of a map or filter runs here and is gone, and what it gives is no list.
			case TCall({expr: TFunction(functionData)}, arguments) if (!isList(code.t)):
				new PhpListSharing().after(functionData.expr, []);
				return afterAll(arguments, own);
			case TFunction(functionData):
				new PhpListSharing().after(functionData.expr, []);
				return without(own, listsIn(functionData.expr));
			case _:
				var result = own;
				TypedExprTools.iter(code, child -> result = after(child, result));
				final changed = changedList(code);
				if (changed != null && result != null && !result.exists(changed.id)) {
					refuse(changed, code.pos);
				}
				return result;
		}
	}

	function afterAll(codes:Array<TypedExpr>, own:OwnLists):OwnLists {
		var result = own;
		for (code in codes) {
			result = after(code, result);
		}
		return result;
	}

	/**
		A pass may follow another one, so the loop is read twice: the second
		time with what the first pass left. A third time would find nothing
		new, because a pass takes the same lists away and gives the same back.
	**/
	function afterLoop(condition:TypedExpr, body:TypedExpr, checkedFirst:Bool, own:OwnLists):OwnLists {
		final outerBreak = atBreak;
		final outerContinue = atContinue;
		atBreak = null;
		var start = own;
		var end = own;
		for (_ in 0...2) {
			atContinue = null;
			final before = checkedFirst ? after(condition, start) : start;
			final passed = both(after(body, before), atContinue);
			end = checkedFirst ? before : after(condition, passed);
			start = both(start, checkedFirst ? passed : end);
		}
		if (checkedFirst) {
			end = after(condition, start);
		}
		final result = both(end, atBreak);
		atBreak = outerBreak;
		atContinue = outerContinue;
		return result;
	}

	/** The lists owned after `variable` gets `value`. **/
	static function given(variable:TVar, value:TypedExpr, own:OwnLists):OwnLists {
		if (own == null) {
			return null;
		}
		final result = without(own, names(variable, value).concat([variable]));
		if (isNew(value)) {
			result.set(variable.id, true);
		}
		return result;
	}

	/** Every list local that some part of `code` gives another value or another name. **/
	static function givenIn(code:TypedExpr):Array<TVar> {
		var found = switch (code.expr) {
			case TVar(variable, value) if (value != null && isList(variable.t)): names(variable, value).concat([variable]);
			case TBinop(OpAssign, target, value) if (isList(target.t) && localOf(target) != null): aliases(value).concat([localOf(target)]);
			case TFunction(functionData): listsIn(functionData.expr);
			case _: [];
		}
		TypedExprTools.iter(code, child -> found = found.concat(givenIn(child)));
		return found;
	}

	/** Whether a value is a list that surely has no name yet. **/
	static function isNew(value:TypedExpr):Bool {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): isNew(inner);
			case TArrayDecl(_): true;
			case TCall(target, _) if (makesList(target)): true;
			// A method keeps no list, so it returns one it made or one it was given.
			case TCall({expr: TField(_, FStatic(_, _) | FInstance(_, _, _))}, arguments):
				Lambda.foreach(arguments, argument -> !isList(argument.t) || isNew(argument));
			case TIf(_, thenBranch, elseBranch): elseBranch != null && isNew(thenBranch) && isNew(elseBranch);
			case TSwitch(_, cases, defaultBody): Lambda.foreach(cases, branch -> isNew(branch.expr)) && (defaultBody == null || isNew(defaultBody));
			case TBlock(statements): PhpComprehensionShape.isComprehension(value) || (statements.length > 0
					&& isNew(statements[statements.length - 1]));
			case _: false;
		}
	}

	/**
		The locals that lose their list to `variable`. The local in which
		Haxe's typer keeps the local that a loop goes over takes none: only the
		loop reads it, and no loop may change that local's list
		(PhpTypedAstLowerer.lowerListLoop).
	**/
	static function names(variable:TVar, value:TypedExpr):Array<TVar> {
		return variable.name == PhpForLoopShape.HAXE_LOCAL && localOf(value) != null ? [] : aliases(value);
	}

	/** The locals whose list a value may be. **/
	static function aliases(value:TypedExpr):Array<TVar> {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): aliases(inner);
			case TLocal(variable): isList(variable.t) ? [variable] : [];
			case TCall(target, _) if (makesList(target)): [];
			case TArrayDecl(values): aliasesOfAll(values);
			// A method can return a list it was given, and no other list that has a name.
			case TCall({expr: TField(_, FStatic(_, _) | FInstance(_, _, _))}, arguments): aliasesOfAll(arguments);
			case TIf(_, thenBranch, elseBranch): aliasesOfAll(elseBranch == null ? [thenBranch] : [thenBranch, elseBranch]);
			case TSwitch(_, cases, defaultBody):
				aliasesOfAll(cases.map(branch -> branch.expr).concat(defaultBody == null ? [] : [defaultBody]));
			case TBlock(statements) if (statements.length > 0):
				PhpComprehensionShape.isComprehension(value) ? [] : aliases(statements[statements.length - 1]);
			case _: listsIn(value);
		}
	}

	static function aliasesOfAll(values:Array<TypedExpr>):Array<TVar> {
		final found:Array<TVar> = [];
		for (value in values) {
			if (isList(value.t)) {
				for (variable in aliases(value)) {
					found.push(variable);
				}
			}
		}
		return found;
	}

	/** Every list local that `code` names. **/
	static function listsIn(code:TypedExpr):Array<TVar> {
		var found = switch (code.expr) {
			case TLocal(variable) if (isList(variable.t)): [variable];
			case _: [];
		}
		TypedExprTools.iter(code, child -> found = found.concat(listsIn(child)));
		return found;
	}

	static function without(own:Map<Int, Bool>, lost:Array<TVar>):Map<Int, Bool> {
		final result = own.copy();
		for (variable in lost) {
			result.remove(variable.id);
		}
		return result;
	}

	/** The lists owned where two ways through the code meet: those that both own. **/
	static function both(left:OwnLists, right:OwnLists):OwnLists {
		return if (left == null) {
			right;
		} else if (right == null) {
			left;
		} else {
			[for (id in left.keys()) if (right.exists(id)) id => true];
		}
	}

	static function refuse(list:TVar, position:Position):Void {
		Context.error("reflaxe.php cannot change "
			+ list.name
			+
			" here, because the list may have another name: Haxe would change it under both names, and PHP only under this one. Change a list in the method that makes it, before another name has it, or change a copy of it, such as final own = "
			+ list.name
			+ ".copy();",
			position);
	}

	static function isList(type:Type):Bool {
		return PhpHaxeTypes.listElement(type) != null;
	}

	static function localOf(value:TypedExpr):Null<TVar> {
		return switch (withoutParentheses(value).expr) {
			case TLocal(variable): variable;
			case _: null;
		}
	}

	static function withoutParentheses(value:TypedExpr):TypedExpr {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): withoutParentheses(inner);
			case _: value;
		}
	}
	#end
}
