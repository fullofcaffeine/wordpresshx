package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Position;
#end

/**
	One mistake that the project API refuses at compile time: its stable
	`WPHX7nnn` code, a one-line summary for the documentation, and the fix,
	a template in which `{0}` and `{1}` stand for names that the place that
	reports the error passes. `PluginErrors` lists them all; `PluginError0`,
	`PluginError1` and `PluginError2` take that many names, so a report
	cannot leave a name out.

	Haxe prints the error as `WPHX7001: <problem>. Fix: <fix>.`. The problem
	names the author's own types, members and values; so does the fix, once
	its names are filled in. wphx reads the code and the fix back from
	Haxe's report and puts them in its diagnostic.
**/
class PluginError {
	public final code:String;

	/** What the mistake is, for the table of codes in the CLI README; one sentence without its final period. */
	public final summary:String;

	/** One action, as an instruction, that removes the mistake; one sentence without its final period, with `{0}` and `{1}` for names. */
	public final fix:String;

	function new(code:String, summary:String, fix:String, names:Int) {
		this.code = code;
		this.summary = summary;
		this.fix = fix;
		for (index in 0...3) {
			if ((fix.indexOf("{" + index + "}") >= 0) != (index < names)) {
				throw code + ": the fix must use exactly the names {0} to {" + (names - 1) + "}: " + fix;
			}
		}
	}

	/** The text Haxe prints: the code, `problem` (one sentence without its final period), and the fix with `names` filled in. */
	function message(problem:String, names:Array<String>):String {
		var filled = fix;
		for (index => name in names) {
			filled = filled.split("{" + index + "}").join(name);
		}
		return code + ": " + problem + ". Fix: " + filled + ".";
	}

	/**
		The candidate closest to `name` by edit distance (the fewest letters
		added, removed or changed), the first of them on a tie; for a fix such
		as "Rename `titel` to `title`".
	**/
	public static function nearest(name:String, candidates:Array<String>):String {
		var best = candidates[0];
		var bestDistance = distance(name, best);
		for (candidate in candidates) {
			final candidateDistance = distance(name, candidate);
			if (candidateDistance < bestDistance) {
				best = candidate;
				bestDistance = candidateDistance;
			}
		}
		return best;
	}

	static function distance(left:String, right:String):Int {
		var previous = [for (index in 0...right.length + 1) index];
		for (row in 1...left.length + 1) {
			final current = [row];
			for (column in 1...right.length + 1) {
				final substitution = previous[column - 1] + (left.charAt(row - 1) == right.charAt(column - 1) ? 0 : 1);
				final deletion = previous[column] + 1;
				final insertion = current[column - 1] + 1;
				current.push(substitution < deletion ? (substitution < insertion ? substitution : insertion) : (deletion < insertion ? deletion : insertion));
			}
			previous = current;
		}
		return previous[right.length];
	}

	#if macro
	function stop<T>(text:String, position:Position):T {
		Context.error(text, position);
		// Not reached, because Context.error throws; the throw gives the method its result type without a value.
		throw text;
	}

	function stopAll<T>(text:String, position:Position):T {
		Context.fatalError(text, position);
		// Not reached, because Context.fatalError throws.
		throw text;
	}
	#end
}

/** A mistake whose fix names nothing. **/
final class PluginError0 extends PluginError {
	public function new(code:String, summary:String, fix:String) {
		super(code, summary, fix, 0);
	}

	#if macro
	/** Stop typing at `position` with this error, as `Context.error` does. */
	public function fail<T>(problem:String, position:Position):T {
		return stop(message(problem, []), position);
	}

	/** Stop the whole compile at `position` with this error, as `Context.fatalError` does. */
	public function fatal<T>(problem:String, position:Position):T {
		return stopAll(message(problem, []), position);
	}

	/** Report this error at `position` and go on typing, as `Context.reportError` does; the compile still fails. */
	public function report(problem:String, position:Position):Void {
		Context.reportError(message(problem, []), position);
	}
	#end
}

/** A mistake whose fix names one thing, `{0}`. **/
final class PluginError1 extends PluginError {
	public function new(code:String, summary:String, fix:String) {
		super(code, summary, fix, 1);
	}

	#if macro
	/** Stop typing at `position` with this error, `name` filled in for `{0}`, as `Context.error` does. */
	public function fail<T>(problem:String, name:String, position:Position):T {
		return stop(message(problem, [name]), position);
	}

	/** Stop the whole compile at `position` with this error, `name` filled in for `{0}`, as `Context.fatalError` does. */
	public function fatal<T>(problem:String, name:String, position:Position):T {
		return stopAll(message(problem, [name]), position);
	}
	#end
}

/** A mistake whose fix names two things, `{0}` and `{1}`. **/
final class PluginError2 extends PluginError {
	public function new(code:String, summary:String, fix:String) {
		super(code, summary, fix, 2);
	}

	#if macro
	/** Stop typing at `position` with this error, `first` and `second` filled in for `{0}` and `{1}`, as `Context.error` does. */
	public function fail<T>(problem:String, first:String, second:String, position:Position):T {
		return stop(message(problem, [first, second]), position);
	}
	#end
}
