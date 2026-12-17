package wordpresshx.cli.project.development;

/** What `HaxeLineComments.scan` found in one Haxe source file. */
enum HaxeCommentScan {
	/**
		`withoutLineComments` is the source with the text of every line
		comment removed: each `//` and the line break after it stay, so every
		other token keeps its line and column. `macros` says whether the file
		declares a macro (the `macro` keyword), applies a build macro
		(`@:build`, `@:autoBuild`, `@:genericBuild`), calls one from a type
		(`MacroType`), or gives a string to the markup parser (`@:markup
		"..."`, `@markup`, or a class of HXX that parses its argument, such as
		`BrowserHxx.lower`), which reads the string's value after its escapes,
		where `\x69mport` or `ma\x63ro` would not show.
	**/
	Scanned(withoutLineComments:String, macros:Bool);

	/** The scan cannot tell with certainty where every line comment is; `reason` says why. */
	Unclassified(reason:String);
}

/**
	Finds the line comments of a Haxe 4.3.7 source file that holds no inline
	markup, so that `wphx dev` can tell a save that changed only their text
	(CommentBlindInputs).

	Haxe's lexer (src/syntax/lexer.ml) makes `//` up to the next `\n` or
	`\r` a CommentLine token, and the parser drops it before parsing
	(parserEntry.ml, process_token; it is only read for completion in an
	editor). So two files that differ only inside line comments, with the
	same line breaks, give every compile the same tokens, each at the same
	line and column.

	Where a comment starts is a question for the lexer alone, which reads
	strings (double-quoted, and single-quoted with `${...}` interpolation,
	which may hold strings of its own), regular expressions (`~/.../`), block
	comments and numbers the same wherever they are. The one exception is
	inline markup: the parser decides where it starts, and the lexer then
	reads its text, in which `//` is no comment (parser.ml,
	handle_xml_literal; lexer.ml, lex_xml and not_xml). This scan does not
	guess where the parser would start markup. It refuses every file that
	could hold markup:

	- a `<` followed by a letter, `_`, `$`, `:`, `/` or `>` outside strings,
	  regular expressions and comments: the start of a named element, a
	  closing tag or a fragment. Type parameters such as `Array<Int>` look
	  the same and are refused too;
	- the text `</>` anywhere: markup whose name is empty (a `<` followed by
	  anything else) ends only there (not_xml), so in a file without it such
	  markup does not end, and Haxe refuses the file.

	Whatever else the scan cannot classify with certainty makes the file
	Unclassified, and wphx dev then builds it as usual:

	- a `#` directive (`#if`, `#line`, `#error`...), or a `#!` header;
	- a line break made of a lone `\r`;
	- a `/` inside the code of a `${...}` interpolation;
	- a number that an identifier character follows right away (`1else`):
	  Haxe's lexer ends the number earlier than a run of identifier
	  characters does;
	- an unterminated string, block comment or regular expression, a
	  character outside ASCII, or a control character, outside strings and
	  comments.

	Markup that imports another file's text (tink_hxx's `{import "file"}`)
	makes that other file's comments markup text; CommentBlindInputs finds it
	in the raw text of every file (`importsMarkup`).
**/
class HaxeLineComments {
	/**
		The Haxe version whose lexer this scan mirrors: the Haxe that compiled
		wphx, which is the version packages/cli/.haxerc pins
		(packages/cli/scripts/build.sh builds with no other). A project that
		compiles with another Haxe gets no comment-blind identity
		(CommentBlindInputs). A change of that pin must audit this scan again
		against the new lexer.ml and parser.ml.
	**/
	public static final AUDITED_HAXE:String = haxe.macro.Compiler.getDefine("haxe");

	static final BUILD_METADATA = ["build", "autoBuild", "genericBuild"];

	/**
		A macro by name (the `macro` keyword, also in `haxe.macro`,
		`MacroType`, a build-macro metadata entry), or code that gives a
		string's value to the markup parser (MARKUP_READERS, `@:markup`).
	**/
	static final MACRO_TEXT = ~/\bmacro\b|\bMacroType\b|@\s*:\s*(?:build|autoBuild|genericBuild)\b|@\s*:?\s*markup\b|\b(?:BrowserHxx|ServerHxx|HxxParserAdapter)\b/;

	/**
		The classes of HXX whose macros give their argument, which may be a
		string, to the markup parser: browser and server HXX, also their
		prototypes, and the parser adapter they share.
	**/
	static final MARKUP_READERS = ["BrowserHxx", "ServerHxx", "HxxParserAdapter"];

	/**
		tink_hxx's `{import "file"}` (also `${import`), which splices another
		file's text into the markup. Before `import`, tink_hxx skips white
		space and HTML comments (Parser.parseChildren, `allow`): a `{` and an
		HTML comment count when `import` follows anywhere later, which is
		extra caution and keeps the check linear.
	**/
	static final MARKUP_IMPORT = ~/\{\s*import/;

	static final MARKUP_IMPORT_AFTER_COMMENT = ~/\{\s*<!--/;

	/** Conditional compilation, which could hide a macro (`#if macro`); Haxe's lexer takes a directive name right after `#` (lexer.ml). */
	static final CONDITIONAL = ~/#(?:if|elseif)\b/;

	/**
		Haxe 4.3.7's number tokens (lexer.ml, `token`), each anchored at the
		start: a hexadecimal integer, an integer, an integer with a float
		suffix, a float with a fraction, with an exponent, and with both. An
		integer before `...` (an interval) is the integer rule's match.
	**/
	static final NUMBERS = [
		~/^0x[0-9a-fA-F](?:_?[0-9a-fA-F])*(?:_?[iu](?:[1-9](?:_?[0-9])*|0)+)?/,
		~/^(?:[1-9](?:_?[0-9])*|0)(?:_?[iu](?:[1-9](?:_?[0-9])*|0)+)?/,
		~/^(?:[1-9](?:_?[0-9])*|0)_?f(?:[1-9](?:_?[0-9])*|0)+/,
		~/^(?:[1-9](?:_?[0-9])*|0)\.[0-9](?:_?[0-9])*(?:_?f(?:[1-9](?:_?[0-9])*|0)+)?/,
		~/^(?:[1-9](?:_?[0-9])*|0)[eE][+-]?[0-9](?:_?[0-9])*(?:_?f(?:[1-9](?:_?[0-9])*|0)+)?/,
		~/^(?:[1-9](?:_?[0-9])*|0)\.[0-9]*[eE][+-]?[0-9](?:_?[0-9])*(?:_?f(?:[1-9](?:_?[0-9])*|0)+)?/
	];

	public static function scan(source:String):HaxeCommentScan {
		return new LineCommentScanner(source).run();
	}

	public static inline function isBuildMetadata(word:String):Bool {
		return BUILD_METADATA.indexOf(word) >= 0;
	}

	public static inline function isMarkupReader(word:String):Bool {
		return MARKUP_READERS.indexOf(word) >= 0;
	}

	/** Whether `text` names a macro or gives a string to the markup parser (MACRO_TEXT). */
	public static function namesMacro(text:String):Bool {
		return MACRO_TEXT.match(text);
	}

	/**
		Whether the raw `text` of a file that the scan cannot classify could
		hold a macro where the scan stopped: `#if` or `#elseif` (`#if macro`),
		or a macro by name (`namesMacro`).
	**/
	public static function mayHoldMacro(text:String):Bool {
		return CONDITIONAL.match(text) || namesMacro(text);
	}

	/**
		Whether the raw `text` of a file could import markup from another
		file (MARKUP_IMPORT), anywhere: in markup, but also in a comment or a
		string, which is only extra caution.
	**/
	public static function importsMarkup(text:String):Bool {
		return MARKUP_IMPORT.match(text)
			|| MARKUP_IMPORT_AFTER_COMMENT.match(text)
			&& text.indexOf("import", MARKUP_IMPORT_AFTER_COMMENT.matchedPos().pos) >= 0;
	}

	/** The length of the longest Haxe number token at the start of `text` (which starts with a digit). */
	public static function numberLength(text:String):Int {
		var longest = 0;
		for (rule in NUMBERS) {
			if (rule.match(text) && rule.matched(0).length > longest) {
				longest = rule.matched(0).length;
			}
		}
		return longest;
	}
}

private class LineCommentScanner {
	final source:String;
	final length:Int;
	final output = new StringBuf();
	var index = 0;
	var macros = false;

	/** 1 after `@`, 2 after `@:`; 0 otherwise. */
	var metadata = 0;

	public function new(source:String) {
		this.source = source;
		this.length = source.length;
	}

	public function run():HaxeCommentScan {
		if (StringTools.startsWith(source, "#!")) {
			return Unclassified("a #! header line");
		}
		// Markup with an empty name ends only at `</>`: without it, no such markup ends, and Haxe refuses the file.
		if (source.indexOf("</>") >= 0) {
			return Unclassified("the text </>, which can end markup");
		}
		// Haxe counts a lone `\r` as a line break, and WordPress.hx's sourceLocation counts only `\n`: there a comment's
		// length could move the columns it records after it.
		var carriage = source.indexOf("\r");
		while (carriage >= 0) {
			if (carriage + 1 >= length || at(carriage + 1) != "\n".code) {
				return Unclassified("a line break made of a lone \\r");
			}
			carriage = source.indexOf("\r", carriage + 2);
		}
		while (index < length) {
			final code = at(index);
			if (code == " ".code || code == "\t".code || code == "\n".code || code == "\r".code) {
				output.addChar(code);
				index++;
				continue;
			}
			final problem = token(code);
			if (problem != null) {
				return Unclassified(problem);
			}
		}
		return Scanned(output.toString(), macros);
	}

	/** Read one token starting at `index` with the character `code`; returns why the file cannot be classified, or null. */
	function token(code:Int):Null<String> {
		final next = index + 1 < length ? at(index + 1) : -1;
		if (code == "/".code && next == "/".code) {
			// A line comment: keep `//`, drop its text up to the line break.
			output.add("//");
			index += 2;
			while (index < length && at(index) != "\n".code && at(index) != "\r".code) {
				index++;
			}
			return null;
		}
		if (code == "/".code && next == "*".code) {
			final end = source.indexOf("*/", index + 2);
			if (end < 0) {
				return "an unterminated block comment";
			}
			copy(end + 2);
			return null;
		}
		final wasMetadata = metadata;
		metadata = 0;
		if (code == '"'.code) {
			final end = doubleQuoted(index + 1);
			if (end < 0) {
				return "an unterminated string";
			}
			copy(end);
			return null;
		}
		if (code == "'".code) {
			final end = singleQuoted(index + 1);
			if (end == -2) {
				return "a / in the code of a ${...} interpolation";
			}
			if (end < 0) {
				return "an unterminated string";
			}
			copy(end);
			return null;
		}
		if (code == "~".code && next == "/".code) {
			final end = regularExpression(index + 2);
			if (end < 0) {
				return "an unterminated or invalid regular expression";
			}
			copy(end);
			return null;
		}
		if (code == "#".code) {
			return "a # directive such as #if";
		}
		if (isIdentifierStart(code)) {
			var end = index + 1;
			while (end < length && isIdentifierPart(at(end))) {
				end++;
			}
			final word = source.substring(index, end);
			copy(end);
			if (word == "macro" || word == "MacroType" || HaxeLineComments.isMarkupReader(word)) {
				macros = true;
			}
			// `@:markup "..."` and `@markup` hand a string to the markup parser, which reads its value after its escapes.
			if ((wasMetadata == 2 && HaxeLineComments.isBuildMetadata(word)) || (wasMetadata > 0 && word == "markup")) {
				macros = true;
			}
			return null;
		}
		if (isDigit(code)) {
			final end = index + HaxeLineComments.numberLength(source.substr(index, 128));
			if (end < length && isIdentifierPart(at(end))) {
				return "a number that an identifier character follows";
			}
			copy(end);
			return null;
		}
		if (code > 0x7e || code < 0x20) {
			return "a character outside printable ASCII";
		}
		switch (code) {
			case "@".code:
				metadata = 1;
			case ":".code:
				metadata = wasMetadata == 1 ? 2 : 0;
			case "<".code if (startsMarkup(next)):
				return "a < that can start markup or type parameters";
			case "`".code | "\\".code:
				return "a character Haxe does not accept here";
			case _:
		}
		copy(index + 1);
		return null;
	}

	/** The index after the closing `"` of a string whose text starts at `start`, or -1. */
	function doubleQuoted(start:Int):Int {
		var position = start;
		while (position < length) {
			final code = at(position);
			if (code == "\\".code) {
				position += 2;
			} else if (code == '"'.code) {
				return position + 1;
			} else {
				position++;
			}
		}
		return -1;
	}

	/**
		The index after the closing `'` of a string whose text starts at
		`start`: -1 when it does not end, -2 when the code of an interpolation
		holds a `/` (a division or a comment, which this scan does not follow).
	**/
	function singleQuoted(start:Int):Int {
		var position = start;
		while (position < length) {
			final code = at(position);
			if (code == "\\".code) {
				position += 2;
			} else if (code == "'".code) {
				return position + 1;
			} else if (code == "$".code && position + 1 < length && at(position + 1) == "$".code) {
				position += 2;
			} else if (code == "$".code && position + 1 < length && at(position + 1) == "{".code) {
				position = interpolation(position + 2);
				if (position < 0) {
					return position;
				}
			} else {
				position++;
			}
		}
		return -1;
	}

	/** The index after the `}` that closes an interpolation whose code starts at `start`, or -1 or -2 as `singleQuoted`. */
	function interpolation(start:Int):Int {
		var position = start;
		var depth = 0;
		while (position < length) {
			final code = at(position);
			if (code == "{".code) {
				depth++;
				position++;
			} else if (code == "}".code) {
				if (depth == 0) {
					return position + 1;
				}
				depth--;
				position++;
			} else if (code == '"'.code) {
				position = doubleQuoted(position + 1);
				if (position < 0) {
					return -1;
				}
			} else if (code == "'".code) {
				position = singleQuoted(position + 1);
				if (position < 0) {
					return position;
				}
			} else if (code == "/".code) {
				return -2;
			} else {
				position++;
			}
		}
		return -1;
	}

	/** The index after a regular expression whose pattern starts at `start` (after `~/`), with its options, or -1. */
	function regularExpression(start:Int):Int {
		var position = start;
		while (position < length) {
			final code = at(position);
			if (code == "\n".code || code == "\r".code) {
				return -1;
			}
			if (code == "\\".code) {
				if (position + 1 >= length || at(position + 1) == "\n".code || at(position + 1) == "\r".code) {
					return -1;
				}
				position += 2;
			} else if (code == "/".code) {
				position++;
				while (position < length && "gimsu".indexOf(String.fromCharCode(at(position))) >= 0) {
					position++;
				}
				// Haxe refuses any other letter as an option.
				if (position < length && at(position) >= "a".code && at(position) <= "z".code) {
					return -1;
				}
				return position;
			} else {
				position++;
			}
		}
		return -1;
	}

	function copy(end:Int):Void {
		output.addSub(source, index, end - index);
		index = end;
	}

	inline function at(position:Int):Int {
		return StringTools.fastCodeAt(source, position);
	}

	/**
		Whether `code`, right after a `<`, can start a markup element: a name
		(lexer.ml, xml_name; a letter outside ASCII is refused as the next
		token), a closing tag, or a fragment (`<>`).
	**/
	static function startsMarkup(code:Int):Bool {
		return isIdentifierStart(code) || code == "$".code || code == ":".code || code == "/".code || code == ">".code;
	}

	static inline function isIdentifierStart(code:Int):Bool {
		return (code >= "a".code && code <= "z".code) || (code >= "A".code && code <= "Z".code) || code == "_".code;
	}

	static inline function isIdentifierPart(code:Int):Bool {
		return isIdentifierStart(code) || isDigit(code);
	}

	static inline function isDigit(code:Int):Bool {
		return code >= "0".code && code <= "9".code;
	}
}
