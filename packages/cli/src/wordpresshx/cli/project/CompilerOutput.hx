package wordpresshx.cli.project;

import wordpresshx._internal.NullFix;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	The errors of a failed Haxe compile of a project (HaxeReport), with each
	reported file located as machine output names it (MachinePaths): a
	project file by its project-relative path, any other file below a named
	root, never by its absolute path (ADR-016). The terminal still shows the
	absolute path of a file outside the project.

	A compile builds its `paths` once, with the roots it passes, such as its
	temporary stage (`<editor-build>`, `<markup-build>`, `<wphx-api>`) or the
	SDK checkout (`<browser-sdk>`), and gives them to its
	`CliFailure` too, so that the failure's message, notes and fixes name a
	file as its `source` does.
**/
class CompilerOutput {
	/** The error of an array of posts, as `Posts.list` gives it, that is used as a `PostList`. */
	static final LIST_FIELD = ~/Array<wordpresshx\.api\.Post(Of<[^\n]*>)?> (has no field (posts|total|pages)\b|should be wordpresshx\.api\.PostList)/;

	/** The function in which Haxe crashed: Haxe says so on a line of its own, without a position. */
	static final CRASHED_IN = ~/While analyzing (\S+)/;

	/** How Haxe starts each error of its null safety check, which `WordPress.requireNullSafety` turns on. */
	public static inline final NULL_SAFETY = " : Null safety: ";

	public static function paths(context:ProjectContext, roots:Array<NamedRoot>):MachinePaths {
		return new MachinePaths(context.bootstrap.root, context.bootstrap.stateRoot, roots);
	}

	/**
		The errors in `stderr`, what a compile run in `cwd` printed there. Only
		stderr is read: Haxe prints `trace`, `Sys.println` and macro
		`Context.info` lines on stdout, and none of them is an error.
	**/
	public static function errors(paths:MachinePaths, stderr:String, cwd:String):Array<HaxeError> {
		return HaxeReport.read(stderr, file -> paths.locate(file, cwd)).errors;
	}

	/** Publish only positioned project checks with their own code and fix, leaving library warnings to Haxe. */
	public static function projectWarnings(paths:MachinePaths, stderr:String, cwd:String):Array<CliFailure> {
		final warnings = HaxeReport.read(stderr, file -> paths.locate(file, cwd)).warnings;
		return [
			for (warning in warnings)
				if (warning.position != null
					&& warning.position.origin == SourceOrigin.Project
					&& warning.code != null
					&& warning.fix != null) new CliFailure(warning.code, warning.message, 0, "haxe-typing-and-plan", null, null, null, [warning], paths)
		];
	}

	/**
		A compile's transcript, for the failure's message: the project's
		files relative to the project root, as the error lines show them, and
		every other file by its absolute path, which the terminal shows so
		that an editor can open it. Machine output names those files with the
		failure's `paths` (CliEventStream).
	**/
	public static function transcript(context:ProjectContext, text:String):String {
		return StringTools.replace(text, context.bootstrap.root + "/", "");
	}

	/** The same for the compile of the markup package, where a `PostDate` has no functions. */
	public static function markupFix(text:String):String {
		return
			text.indexOf("wordpresshx.api.PostDate") >= 0 ? "Let the loader give the markup a text of the date, such as a field `day: post.date.formatDate()` in the record that it returns." : "Fix the reported Haxe source error; code in the markup package must be code reflaxe.php compiles.";
	}

	/**
		What to do about the errors of `text`. `Refused` and `Failed` of
		`Posts` had no value, or one less, until they got a reason and a
		failure, and Haxe's own error for the old form does not show the new
		one: it names two types, or only says "Not enough arguments". The same
		holds for a post's date, a `PostDate`, which was the text `dateGmt`.
	**/
	public static function fix(text:String):String {
		final crash = crashFix(text);
		if (crash != null) {
			return crash;
		}
		if (text.indexOf("(reason : wordpresshx.api.PostRefusal) -> ") >= 0) {
			return "Write `Refused(_)` instead of `Refused`, such as `case Refused(_):`, or `Refused(reason)` to read why the write was refused.";
		}
		if (text.indexOf("failure : wordpresshx.api.PostFailure) -> ") >= 0) {
			return "Write `Failed(_)` instead of `Failed`, such as `case Failed(_):`, or `Failed(failure)` to read `failure.code`; "
				+ "after `Posts.create`, `Failed(post, failure)`.";
		}
		if (text.indexOf("has no field dateGmt") >= 0) {
			return "Read `date` instead of `dateGmt`: `post.date.formatDate()` shows it, `post.date.siteText()` and `post.date.gmtText()` are texts of it, "
				+ "and `date: post.date` in a write leaves it as it is.";
		}
		if (text.indexOf("wordpresshx.api.PostDate should be ") >= 0) {
			return
				"A `PostDate` is not a text: write it as it is, such as `date: post.date`, or take a text of it with `formatDate()`, `siteText()` or `gmtText()`.";
		}
		if (LIST_FIELD.match(text)) {
			return
				"An array of posts, as `Posts.list` gives it, holds the posts themselves: remove `.posts`. `Posts.listWithTotal` counts all the posts that match and has `posts`, `total` and `pages`; it lists what the current user may read, so it is no replacement for `Posts.listWithoutPermissionCheck`, which has no total.";
		}
		if (text.indexOf("PostDateInText") >= 0) {
			return
				"Say how the text shows the date: `formatDate()` and `formatTime()` for a visitor, or `gmtText()`, such as `'On ${post.date.formatDate()}'`.";
		}
		if (text.indexOf("wordpresshx.api.PostQuery") >= 0) {
			return "Remove `PostQuery`: `Posts.list(Post, {status: Draft, perPage: 5})` takes the options that `Posts.query` took.";
		}
		final any = "Fix the reported Haxe source error and rerun the command.";
		return text.indexOf("Not enough arguments") >= 0 ? any
			+ " After `Posts.create`, `Failed` has two values: write `Failed(post, _)` instead of `Failed(post)`, or `Failed(_)`." : any;
	}

	/** What to do when Haxe 4.3.7 crashed at a `throw` in an object, or null for another failure. */
	public static function crashFix(text:String):Null<String> {
		return text.indexOf('Invalid_argument("List.map2")') >= 0
			&& CRASHED_IN.match(text) ? "Haxe's compiler crashed in `" + CRASHED_IN.matched(1) +
				"`. It does so at a `throw` that is a value in an object with another value after it, such as `{minutes: throw \"later\", servings: 2}`: write the `throw` before the object." : null;
	}

	/** What to do about each error of `text`: one fix for each kind of null that Haxe found, or `fix`. */
	public static function fixes(text:String):Array<String> {
		final fixes = [];
		for (line in text.split("\n")) {
			final at = line.indexOf(NULL_SAFETY);
			if (at >= 0) {
				final found = NullFix.of(StringTools.trim(line.substr(at + NULL_SAFETY.length)));
				if (!fixes.contains(found)) {
					fixes.push(found);
				}
			}
		}
		return fixes.length == 0 ? [fix(text)] : fixes;
	}

	public static function root(path:String, token:String, origin:SourceOrigin):NamedRoot {
		return MachinePaths.root(path, token, origin);
	}
}
