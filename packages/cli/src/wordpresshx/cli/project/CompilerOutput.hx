package wordpresshx.cli.project;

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
	SDK checkout (`<browser-sdk>`, `<reflaxe>`), and gives them to its
	`CliFailure` too, so that the failure's message, notes and fixes name a
	file as its `source` does.
**/
class CompilerOutput {
	/** The error of an array of posts, as `Posts.list` gives it, that is used as a `PostList`. */
	static final LIST_FIELD = ~/Array<wordpresshx\.api\.Post(Of<[^\n]*>)?> (has no field (posts|total|pages)\b|should be wordpresshx\.api\.PostList)/;

	/** How Haxe starts each error of its null safety check, which `WordPress.requireNullSafety` turns on. */
	public static inline final NULL_SAFETY = " : Null safety: ";

	/** An error of that check that names the two types, which are the same when only Haxe's reading of the code makes the value nullable. */
	static final NULL_TYPES = ~/nullable value of (.+) as (.+)$/;

	static inline final NULL_FIX = "This value can be null. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value ?? other`.";

	/** The end of the error of an `author` or `parent` of `Posts.list` that can be null: `TypedReadMacros` passes it to this function. */
	static inline final NULL_READ_ID = "of function \"givenId\".";

	static inline final NULL_READ_ID_FIX = "This ID can be null, and `Posts.list` would then not know whose posts to give. Test it first, such as "
		+ "`if (id == null) return [];`, or leave out the option for the posts of all.";

	/** The same for a list of IDs, the `ids` or `exclude` of `Posts.list`. */
	static inline final NULL_READ_IDS = "of function \"givenIds\".";

	static inline final NULL_READ_IDS_FIX = "This list of IDs can be null. Test it first, such as `if (id == null) return [];`, or say what to use "
		+ "then: `exclude: ids ?? []` leaves no post out, and `ids: ids ?? []` finds none.";

	/** The end of the error of a value in a text that can be null: `NullCopies` passes a copy of the value to this function. */
	static inline final NULL_IN_TEXT = "of function \"addToText\".";

	static inline final NULL_IN_TEXT_FIX = "This value can be null, and the text would then hold the word `null`. Say what to write then, "
		+ "such as `\"On \" + (value ?? \"\")` or `'On ${value ?? \"\"}'`, or test it first, such as `if (value == null) return ...;`.";

	static inline final NULL_CONTENT_FIX = "`Posts.renderedContent` is null for a post that this visitor may not see, such as one with a password. "
		+ "Write `Posts.renderedContent(post) ?? Posts.noContent()` to show the post without its content, or leave the post out.";

	/** The end of the error of a type check, which browser HXX also puts around the value of a prop and Haxe reports at the author's value. */
	static inline final NULL_TYPE_CHECK = "nullable value to not nullable type.";

	static inline final NULL_TYPE_CHECK_FIX = "This value can be null, and a type check `(value : Type)` takes no null; neither does a required prop, or a prop of an HTML element or a WordPress component. "
		+
		"Say what to use then, such as `value ?? other` or `className={value ?? \"\"}`, or test it first, such as `if (value == null) return ...;` or `<if {value != null}>...</if>`.";

	/** The end of the error of a null where a function gives a `BrowserNode`, one element of the editor. */
	static inline final NULL_ELEMENT = " as wordpress.hx.gutenberg.browser.BrowserNode";

	static inline final NULL_ELEMENT_FIX = "A `BrowserNode` is an element, never null. A component that can show nothing returns `ReactNode`, which includes null: "
		+ "`static function Note(props:NoteProps):ReactNode`. An edit or save view returns an empty element: `<></>`.";

	public static function paths(context:ProjectContext, roots:Array<NamedRoot>):MachinePaths {
		return new MachinePaths(context.bootstrap.root, context.bootstrap.stateRoot, roots);
	}

	/**
		The errors in `stderr`, what a compile run in `cwd` printed there. Only
		stderr is read: Haxe prints `trace`, `Sys.println` and macro
		`Context.info` lines on stdout, and none of them is an error.
	**/
	public static function errors(paths:MachinePaths, stderr:String, cwd:String):Array<HaxeError> {
		return HaxeReport.read(stderr, file -> paths.locate(file, cwd));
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

	/** What to do about each error of `text`: one fix for each kind of null that Haxe found, or `fix`. */
	public static function fixes(text:String):Array<String> {
		final fixes = [];
		for (line in text.split("\n")) {
			final at = line.indexOf(NULL_SAFETY);
			if (at >= 0) {
				final found = nullFix(StringTools.trim(line.substr(at + NULL_SAFETY.length)));
				if (!fixes.contains(found)) {
					fixes.push(found);
				}
			}
		}
		return fixes.length == 0 ? [fix(text)] : fixes;
	}

	/**
		What to do about one error of Haxe's null safety check. Some name a
		value that cannot be null there, since Haxe does not follow every
		test, and the message alone does not say what to write instead.
	**/
	static function nullFix(message:String):String {
		if (StringTools.endsWith(message, NULL_IN_TEXT)) {
			return NULL_IN_TEXT_FIX;
		}
		if (StringTools.endsWith(message, NULL_TYPE_CHECK)) {
			return NULL_TYPE_CHECK_FIX;
		}
		if (StringTools.startsWith(message, "Cannot return ") && StringTools.endsWith(message, NULL_ELEMENT)) {
			return NULL_ELEMENT_FIX;
		}
		if (StringTools.startsWith(message, "Cannot concatenate two nullable values")) {
			return "Both values can be null. When a test before this line leaves out both, Haxe does not follow it here: "
				+ "write a text with the two in it, such as `'$first$second'`. Otherwise say what to use for each: `(first ?? \"\") + (second ?? \"\")`.";
		}
		if (message.indexOf("should have an initial value or should be initialized in constructor") >= 0) {
			return "Give the field a value where it is declared or in the constructor, or make its type `Null<...>`.";
		}
		if (message.indexOf("should have an initial value") >= 0) {
			return "Give the field a value where it is declared, such as `static var counter = 0;`, or make its type `Null<...>`.";
		}
		if (message.indexOf("until all instance fields are initialized") >= 0) {
			return "Set every field in the constructor first, and call methods or pass `this` on after that.";
		}
		if (StringTools.startsWith(message, "Cannot use nullable value as condition")) {
			return
				"This value can be null, as an optional `?active:Bool` is when it was not given. Say that it must be true: `if (value == true)`, or `<if {value == true}>` in a view.";
		}
		if (StringTools.endsWith(message, "not-nullable argument of function \"second\".")) {
			return "This state takes no null, and the value that `set` gets can be null. Say what to set then, such as `state.set(value ?? \"\")`, "
				+ "or let the state start as `useState((null : Null<String>))`, which takes one.";
		}
		if (StringTools.startsWith(message, "Cannot access \"length\"")
			|| StringTools.startsWith(message, "Cannot perform array access")) {
			return "This text or list can be null; for a list, a loop, `map` and `filter` also read its `length` and its items. Test it first, such as "
				+
				"`if (value == null) return ...;`, or say what to use then: `value?.length ?? 0`, or an empty list, such as `(items ?? []).map(...)` or `<for {item in items ?? []}>`.";
		}
		if (StringTools.endsWith(message, NULL_READ_ID)) {
			return NULL_READ_ID_FIX;
		}
		if (StringTools.endsWith(message, NULL_READ_IDS)) {
			return NULL_READ_IDS_FIX;
		}
		if (StringTools.startsWith(message, "Cannot access \"")) {
			return "The value before the dot can be null, as `Posts.find` gives for a post that is not there. Test it first, such as "
				+ "`if (value == null) return ...;`, or say what to use then: `value?.field ?? other`.";
		}
		if (NULL_TYPES.match(message)) {
			final given = NULL_TYPES.matched(1);
			final wanted = NULL_TYPES.matched(2);
			if (given == wanted) {
				return "A part of this value can be null. After `case null` in a `switch`, Haxe does not know that the other cases have a value: "
					+ "test with `if (value == null) return ...;` before it. For `map[key]`, say what to use then: `map[key] ?? other`.";
			}
			if (StringTools.startsWith(given, "{")) {
				final fields = nullFields(given, wanted);
				if (fields.length > 0) {
					return fields.length == 1
						&& fields[0].type == "wordpresshx.api.RenderedContent" ? NULL_CONTENT_FIX : "Haxe marks the whole record, but only " +
							[for (field in fields) '`${field.name}`'].join(" and ") + " can be null: say what to use then, such as `" + fields[0].name +
							": value ?? other`, or test the value first.";
				}
			}
			if (given == "Null<wordpresshx.api.RenderedContent>") {
				return NULL_CONTENT_FIX;
			}
		}
		return NULL_FIX;
	}

	/** The fields that `given`, a record as Haxe writes its type, may have as null and `wanted` may not. */
	static function nullFields(given:String, wanted:String):Array<{name:String, type:String}> {
		final field = ~/(\w+) : Null<([^ ]+)>/;
		final fields = [];
		var rest = given;
		while (field.match(rest)) {
			if (wanted.indexOf(" " + field.matched(1) + " : Null<") < 0) {
				fields.push({name: field.matched(1), type: field.matched(2)});
			}
			rest = field.matchedRight();
		}
		return fields;
	}

	public static function root(path:String, token:String, origin:SourceOrigin):NamedRoot {
		return MachinePaths.root(path, token, origin);
	}
}
