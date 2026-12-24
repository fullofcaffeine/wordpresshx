package wordpresshx._internal;

/**
	What to do about an error of Haxe's null safety check, which
	`WordPress.requireNullSafety` turns on for the project's code. `wphx` shows
	it below the errors of its compiles, and `EditorNullErrors` after the error
	that an editor shows.
**/
final class NullFix {
	/** An error of that check that names the two types, which are the same when only Haxe's reading of the code makes the value nullable. */
	static final NULL_TYPES = ~/nullable value of (.+) as (.+)$/;

	static inline final NULL_FIX = "This value can be null. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value ?? other`.";

	/** The end of the error of an `author` or `parent` of `Posts.list` that can be null: `TypedReadMacros` passes it to this function. */
	static inline final NULL_READ_ID = "of function \"givenId\".";

	static inline final NULL_READ_ID_FIX = "This ID can be null, and `Posts.list` would then not know whose posts to give. Test it first, such as "
		+ "`if (id == null) return [];`, or leave out the option for the posts of all.";

	/** The same for a list of IDs, the `ids` or `exclude` of `Posts.list`. */
	static inline final NULL_READ_IDS = "of function \"givenIds\".";

	static inline final NULL_READ_IDS_FIX = "This list of IDs can be null. Test it first, such as `if (ids == null) return [];`, or say what to use "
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

	/**
		What to do about one error of Haxe's null safety check. Some name a
		value that cannot be null there, since Haxe does not follow every
		test, and the message alone does not say what to write instead.
	**/
	public static function of(message:String):String {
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
}
