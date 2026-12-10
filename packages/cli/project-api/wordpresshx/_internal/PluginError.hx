package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Position;
#end

/**
	One compile-time error of the project API: its stable `WPHX7nnn` code, a
	one-line summary for the documentation, and the fix that every report of
	it ends with. `PluginErrors` lists them all.

	Haxe prints the error as `WPHX7001: <problem>. Fix: <fix>.`. The problem
	is written where the error is reported and names the author's own types
	and members; the code and the fix come from here. wphx reads the code and
	the fix back from Haxe's report and puts them in its diagnostic as `code`
	and `remediations`.
**/
final class PluginError {
	public final code:String;

	/** What the error means, for the table of codes in the CLI README; one sentence without its final period. */
	public final summary:String;

	/** One concrete action that removes the error, as an instruction; one sentence without its final period. */
	public final fix:String;

	public function new(code:String, summary:String, fix:String) {
		this.code = code;
		this.summary = summary;
		this.fix = fix;
	}

	/** The text Haxe prints: the code, `problem` (one sentence without its final period), and the fix. */
	public function message(problem:String):String {
		return code + ": " + problem + ". Fix: " + fix + ".";
	}

	#if macro
	/** Stop typing at `position` with this error, as `Context.error` does. */
	public function fail<T>(problem:String, position:Position):T {
		Context.error(message(problem), position);
		// Not reached, because Context.error throws; the throw gives the method its result type without a value.
		throw message(problem);
	}

	/** Stop the whole compile at `position` with this error, as `Context.fatalError` does. */
	public function fatal<T>(problem:String, position:Position):T {
		Context.fatalError(message(problem), position);
		// Not reached, because Context.fatalError throws.
		throw message(problem);
	}

	/** Report this error at `position` and go on typing, as `Context.reportError` does; the compile still fails. */
	public function report(problem:String, position:Position):Void {
		Context.reportError(message(problem), position);
	}
	#end
}
