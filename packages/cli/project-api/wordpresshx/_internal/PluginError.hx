package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Position;
#end

/**
	One mistake that the project API refuses at compile time: its stable
	`WPHX7nnn` code, a one-line summary for the documentation, and the fix,
	a template in which a name in braces, such as `{option}`, stands for a
	name that the place that reports the error passes, in the order the
	placeholders first appear. `PluginErrors` lists them all; `PluginError0`,
	`PluginError1` and `PluginError2` take that many names, so a report
	cannot leave a name out.

	Haxe prints the error as `WPHX7001: <problem>. Fix: <fix>.`. The problem
	names the author's own types, members and values; so does the fix, once
	its names are filled in. wphx reads the code and the fix back from
	Haxe's report and puts them in its diagnostic.
**/
class PluginError {
	static final PLACEHOLDER = ~/\{([a-z][A-Za-z0-9]*)\}/;

	/** The longest piece of author code that a report quotes, before `...`. */
	static inline final QUOTE_LENGTH = 60;

	/** The most options a fix lists by name; a longer list is referred to the CLI README. */
	static inline final LISTED_OPTIONS = 6;

	/** The largest edit distance at which an unknown name is taken for a misspelling of a known one. */
	static inline final MISSPELLING = 2;

	public final code:String;

	/** What the mistake is, for the table of codes in the CLI README; one sentence without its final period. */
	public final summary:String;

	/** One action, as an instruction, that removes the mistake; one sentence without its final period, with placeholders such as `{option}`. */
	public final fix:String;

	/** The placeholders of `fix`, in the order they first appear: the order of the names a report passes. */
	final placeholders:Array<String>;

	function new(code:String, summary:String, fix:String, names:Int) {
		this.code = code;
		this.summary = summary;
		this.fix = fix;
		this.placeholders = [];
		var rest = fix;
		while (PLACEHOLDER.match(rest)) {
			if (placeholders.indexOf(PLACEHOLDER.matched(1)) < 0) {
				placeholders.push(PLACEHOLDER.matched(1));
			}
			rest = PLACEHOLDER.matchedRight();
		}
		if (placeholders.length != names) {
			throw code
				+ ": the fix must have "
				+ names
				+ (names == 1 ? " placeholder" : " placeholders")
				+ ", not "
				+ placeholders.length
				+ ": "
				+ fix;
		}
	}

	/**
		The text Haxe prints: the code, `problem` (one sentence without its
		final period), and the fix with `names` in its placeholders. Each
		placeholder is replaced once, so a name that holds `{option}` stays as
		it is.
	**/
	function message(problem:String, names:Array<String>):String {
		final filled = new StringBuf();
		var rest = fix;
		while (PLACEHOLDER.match(rest)) {
			filled.add(PLACEHOLDER.matchedLeft());
			filled.add(names[placeholders.indexOf(PLACEHOLDER.matched(1))]);
			rest = PLACEHOLDER.matchedRight();
		}
		filled.add(rest);
		return code + ": " + problem + ". Fix: " + filled.toString() + ".";
	}

	/**
		Author code or a value as a report quotes it: on one line, each line
		break, tab or other control character written as an escape such as
		`\n`, and at most `QUOTE_LENGTH` characters before `...`. A report is
		one line, so that wphx can read its code and fix back.
	**/
	public static function quote(text:String):String {
		final escaped = new StringBuf();
		for (index in 0...text.length) {
			final code = text.charCodeAt(index);
			escaped.add(switch code {
				case 0x0a: "\\n";
				case 0x0d: "\\r";
				case 0x09: "\\t";
				case _ if (code < 0x20 || code == 0x7f): "\\u" + StringTools.hex(code, 4);
				case _: text.charAt(index);
			});
		}
		final result = escaped.toString();
		return result.length <= QUOTE_LENGTH ? result : result.substr(0, QUOTE_LENGTH) + "...";
	}

	/**
		What to rename an unknown option `name` to, for a fix such as "Rename
		`titel` to `title`, or remove it": the closest of `options` when it is
		a likely misspelling, else the options themselves, or for a long list
		the place in the CLI README that lists the options of `owner`.
	**/
	public static function optionChoice(name:String, options:Array<String>, owner:String):String {
		final close = misspelled(name, options);
		if (close != null) {
			return "`" + close + "`";
		}
		if (options.length > LISTED_OPTIONS) {
			return "one of the options that the CLI README lists for `" + owner + "`";
		}
		return choices(options);
	}

	/**
		What to rename an unknown name `name` to when `names` are all the
		names it may be, such as the fields of a settings class: the closest
		of them when it is a likely misspelling, else all of them.
	**/
	public static function nameChoice(name:String, names:Array<String>):String {
		final close = misspelled(name, names);
		return close == null ? choices(names) : "`" + close + "`";
	}

	/** The closest of `names` to `name` when it is a likely misspelling of it, else null. */
	public static function misspelled(name:String, names:Array<String>):Null<String> {
		var best = names[0];
		var bestDistance = distance(name, best);
		for (candidate in names) {
			final candidateDistance = distance(name, candidate);
			if (candidateDistance < bestDistance) {
				best = candidate;
				bestDistance = candidateDistance;
			}
		}
		// Half of a short name is another name: `sku` is not a misspelt `slug`.
		return bestDistance <= MISSPELLING && bestDistance * 2 <= name.length ? best : null;
	}

	/** `names` in backticks, joined as `a`, `b` or `c`. */
	static function choices(names:Array<String>):String {
		final quoted = [for (name in names) "`" + name + "`"];
		return quoted.length == 1 ? quoted[0] : quoted.slice(0, quoted.length - 1).join(", ") + " or " + quoted[quoted.length - 1];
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
	/** The packages of the SDK types that an author imports by their short names. */
	static final SHORT_TYPE_PACKAGES = ["wordpress.hx.hxx.", "wordpress.hx.output.", "wordpresshx.api."];

	/**
		A type as every report prints it: compact, as `Array<{title:String}>`
		or `(title:String) -> Void`, and the SDK's own types by their short
		names, such as `ServerMarkup`, `ValidatedUrl` and `Post`.
	**/
	public static function typeText(type:haxe.macro.Type):String {
		return compactType(haxe.macro.TypeTools.toString(type));
	}

	/** `text`, a type as Haxe prints it, in the compact form of `typeText`. */
	public static function compactType(text:String):String {
		var result = StringTools.replace(StringTools.replace(StringTools.replace(text, " : ", ":"), "{ ", "{"), " }", "}");
		for (pack in SHORT_TYPE_PACKAGES) {
			result = StringTools.replace(result, pack, "");
		}
		return result;
	}

	/**
		Report `error` again, unchanged, at its position: an error that left a
		macro's `Context.typeExpr`, which the outermost macro reports so that
		Haxe lists it among an editor's diagnostics (`WordPress.plugin` with
		`-D wordpress-hx-ide`). It already has its words, and, when it comes
		from a PluginErrors entry, its code and fix.
	**/
	public static function reportAgain<T>(error:haxe.macro.Expr.Error):T {
		Context.error(error.message, error.pos);
		// Not reached, because Context.error throws; the throw gives the function its result type without a value.
		throw error;
	}

	/**
		Report an error of Haxe's own at `position`, with the fix for it, and
		go on, as `Context.reportError` does. It has no code, because it is not
		a mistake that the project API finds. `wphx check` prints the same
		error from Haxe's own report.
	**/
	public static function reportFromHaxe(message:String, fix:String, position:Position):Void {
		Context.reportError(message + " Fix: " + fix, position);
	}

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

/** A mistake whose fix has one placeholder. **/
final class PluginError1 extends PluginError {
	public function new(code:String, summary:String, fix:String) {
		super(code, summary, fix, 1);
	}

	#if macro
	/** Stop typing at `position` with this error, `name` in its placeholder, as `Context.error` does. */
	public function fail<T>(problem:String, name:String, position:Position):T {
		return stop(message(problem, [name]), position);
	}

	/** Stop the whole compile at `position` with this error, `name` in its placeholder, as `Context.fatalError` does. */
	public function fatal<T>(problem:String, name:String, position:Position):T {
		return stopAll(message(problem, [name]), position);
	}

	/** Report this error at `position`, `name` in its placeholder, and go on typing, as `Context.reportError` does; the compile still fails. */
	public function report(problem:String, name:String, position:Position):Void {
		Context.reportError(message(problem, [name]), position);
	}

	/** Warn at `position` with this error, `name` in its placeholder, as `Context.warning` does; the compile goes on. */
	public function warn(problem:String, name:String, position:Position):Void {
		Context.warning(message(problem, [name]), position);
	}
	#end
}

/** A mistake whose fix has two placeholders, filled in the order they first appear. **/
final class PluginError2 extends PluginError {
	public function new(code:String, summary:String, fix:String) {
		super(code, summary, fix, 2);
	}

	#if macro
	/** Stop typing at `position` with this error, `first` and `second` in its placeholders in the order they first appear, as `Context.error` does. */
	public function fail<T>(problem:String, first:String, second:String, position:Position):T {
		return stop(message(problem, [first, second]), position);
	}

	/** Stop the whole compile at `position` with this error, `first` and `second` in its placeholders, as `Context.fatalError` does. */
	public function fatal<T>(problem:String, first:String, second:String, position:Position):T {
		return stopAll(message(problem, [first, second]), position);
	}
	#end
}
