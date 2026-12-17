package wordpresshx.cli.project.development;

/** What `HaxeLineComments.scan` found in one Haxe source file. */
enum HaxeCommentScan {
	/**
		`withoutLineComments` is the source with the text of every line
		comment removed: each `//` and the line break after it stay, so every
		other token keeps its line and column. `macros` says whether the file
		declares a macro (the `macro` keyword), applies a build macro
		(`@:build`, `@:autoBuild`, `@:genericBuild`) or calls one from a type
		(`MacroType`), also inside inline markup, whose expressions the markup
		parser types; or whether it gives a string to the markup parser
		(`@:markup "..."`, `@markup`, or a class of HXX that parses its
		argument, such as `BrowserHxx.lower`), which reads the string's value,
		after its escapes, where `\x69mport` or `ma\x63ro` would not show
		(`HaxeLineComments.namesMacro`).
	**/
	Scanned(withoutLineComments:String, macros:Bool);

	/** The scan cannot tell with certainty where every line comment is; `reason` says why. */
	Unclassified(reason:String);
}

/**
	The last token that is not a comment, as far as it decides what a `<`
	after it is: a comparison or type parameters, or the start of inline
	markup (Haxe's parser reads markup where an expression starts).
**/
private enum Previous {
	/**
		An identifier that starts with a capital letter (a type or a
		constant), a literal, `]`, a `)` that closes an expression, or a
		field name after `.`: no expression starts after it, so `<` is a
		comparison or type parameters.
	**/
	Value;

	/** An identifier that starts with a lowercase letter or `_`, not after `.`: a variable, or one of Haxe's keywords, which are all lowercase. */
	Word;

	/** The name of a function in its declaration (`function name`), which type parameters may follow. */
	DeclaredName;

	/** The name of a metadata entry (`@name`, `@:name`, and its dotted parts). */
	MetaName;

	/** A `.` right after a metadata name: the next identifier continues the name. */
	MetaDot;

	/** A single `.`: an identifier after it is a field name. */
	Dot;

	/** `>` on its own: the end of type parameters, or a comparison. */
	Closing;

	/**
		`:` outside metadata, `->` or `=>`: an expression starts after it (an
		object field's value, a case body, the last part of `?:`, the body of
		an arrow function, a map value), and so may a type, which can be
		parenthesized (`function f():(String)`, `Int->(Int)`).
	**/
	Colon;

	/** `}`: the end of a block, after which an expression starts, or of an object, after which none does. */
	BraceClose;

	/** A `)` whose `(` may open a parenthesized expression or a part after which an expression starts. */
	Unknown;

	/**
		A token after which an expression starts: every other operator or
		punctuation (`(`, `[`, `{`, `,`, `;`, `=`, `?`, `...`), the start of
		the file, and the end of inline markup.
	**/
	Other;
}

/**
	Finds the line comments of a Haxe 4.3.7 source file, so that `wphx dev`
	can tell a save that changed only their text (CommentBlindInputs).

	Haxe's lexer (src/syntax/lexer.ml) makes `//` up to the next `\n` or
	`\r` a CommentLine token, and the parser drops it before parsing
	(parserEntry.ml, process_token; it is only read for completion in an
	editor). So two files that differ only inside line comments, with the
	same line breaks, give every compile the same tokens, each at the same
	line and column.

	The scan has to find the same comments as Haxe's lexer: it skips strings
	(double-quoted, and single-quoted with `${...}` interpolation, which may
	hold strings of its own), regular expressions (`~/.../`), block comments
	and inline markup, whose text it keeps. In markup, `//` is text.

	Haxe reads inline markup where its parser starts an expression and finds
	a `<` (grammar.mly, `expr`; parser.ml, handle_xml_literal). The lexer
	then reads up to the tag that closes the first one, counting nested tags
	of the same name; the name may be empty (lexer.ml, lex_xml and not_xml).
	The scan reads it the same way where an expression certainly starts:
	after an operator or punctuation, `:`, `->`, `=>`, the head of `if`,
	`while`, `for`, `catch` or a function, and the keywords `return`,
	`throw`, `else`, `do`, `try`, `in`, `case`, `switch` and `inline`. A
	`<` is a comparison or type parameters only where no expression can
	start: after an identifier with a capital letter, a literal, `]`, a `)`
	that closes an expression, a field name, `this`, `null`, `true`,
	`false`, and the name of a function being declared, which needs the
	`function` keyword right before it (a metadata name such as `@function`
	is not that keyword). Every other `<` makes the file Unclassified, also
	after any other lowercase word: a variable (`i < n`), but possibly a
	keyword that the lists here do not name. Whenever the scan is not sure,
	it takes the side on which the file stands for its own bytes.

	Whatever the scan cannot classify with certainty makes the file
	Unclassified, and wphx dev then builds it as usual:

	- a `#` directive (`#if`, `#line`, `#error`...), or a `#!` header;
	- a `<` that could be either a comparison or markup (above);
	- markup that does not end, or whose tag names hold a character outside
	  ASCII (this scan reads ASCII names only);
	- a line break made of a lone `\r`;
	- a `/` inside the code of a `${...}` interpolation;
	- an unterminated string, block comment or regular expression, an
	  unbalanced `)`, a character outside ASCII, or a control character,
	  outside strings, comments and markup.

	Markup that imports another file's text (tink_hxx's `{import "file"}`)
	is read like any other here; CommentBlindInputs finds it in the raw text
	(`importsMarkup`), because then that other file's comments are markup.
**/
class HaxeLineComments {
	static final BUILD_METADATA = ["build", "autoBuild", "genericBuild"];

	/** The keywords whose parenthesized part an expression follows: `if (c) e`, `function (x) e`... (not `switch`, whose parentheses are part of its expression). */
	static final PARENTHESIZED_HEADS = ["if", "while", "for", "catch", "function"];

	/** The keywords that an expression follows, and so markup may: `return <b/>` (grammar.mly, `expr`, and `in` in `expr_next`). */
	static final EXPRESSION_KEYWORDS = ["return", "throw", "else", "do", "try", "in", "case", "switch", "inline"];

	/** The keywords that are values, which a binary operator may follow (grammar.mly, `expr`: `expr_next` after them). */
	static final VALUE_KEYWORDS = ["this", "null", "true", "false"];

	/** Other keywords: none of them can be the name of a declared function (`function new` can, so it is not here). */
	static final OTHER_KEYWORDS = [
		"var",
		"final",
		"macro",
		"break",
		"continue",
		"default",
		"class",
		"interface",
		"enum",
		"abstract",
		"typedef",
		"extends",
		"implements",
		"import",
		"using",
		"package",
		"static",
		"public",
		"private",
		"override",
		"dynamic",
		"extern",
		"operator",
		"overload",
		"is"
	];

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

	public static function scan(source:String):HaxeCommentScan {
		return new LineCommentScanner(source).run();
	}

	public static inline function isBuildMetadata(word:String):Bool {
		return BUILD_METADATA.indexOf(word) >= 0;
	}

	public static inline function isParenthesizedHead(word:String):Bool {
		return PARENTHESIZED_HEADS.indexOf(word) >= 0;
	}

	public static inline function isExpressionKeyword(word:String):Bool {
		return EXPRESSION_KEYWORDS.indexOf(word) >= 0;
	}

	public static inline function isValueKeyword(word:String):Bool {
		return VALUE_KEYWORDS.indexOf(word) >= 0;
	}

	/** Whether `word` is a keyword that this scan names, other than `new`. */
	public static function isNamedKeyword(word:String):Bool {
		return isExpressionKeyword(word) || isValueKeyword(word) || isParenthesizedHead(word) || OTHER_KEYWORDS.indexOf(word) >= 0;
	}

	/** Whether `text` names a macro or gives a string to the markup parser (MACRO_TEXT). The scan checks the text of inline markup with it. */
	public static function namesMacro(text:String):Bool {
		return MACRO_TEXT.match(text);
	}

	public static inline function isMarkupReader(word:String):Bool {
		return MARKUP_READERS.indexOf(word) >= 0;
	}

	/** Conditional compilation, which could hide a macro (`#if macro`); Haxe's lexer takes a directive name right after `#` (lexer.ml). */
	static final CONDITIONAL = ~/#(?:if|elseif)\b/;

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
}

private class LineCommentScanner {
	final source:String;
	final length:Int;
	final output = new StringBuf();
	var index = 0;
	var macros = false;
	var previous:Previous = Other;

	/** 1 after `@`, 2 after `@:`; 0 otherwise. */
	var metadata = 0;

	/**
		The last token, while it is a lowercase word that is not a metadata or
		field name (`previous` is Word), and empty otherwise: the keyword
		`function` makes the next identifier a declared name.
	**/
	var lastWord = "";

	/** For each open `(`: what its `)` is (Value: it ends an expression; Other: an expression starts after it; Unknown). */
	final parentheses:Array<Previous> = [];

	public function new(source:String) {
		this.source = source;
		this.length = source.length;
	}

	public function run():HaxeCommentScan {
		if (StringTools.startsWith(source, "#!")) {
			return Unclassified("a #! header line");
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
		final wordBefore = lastWord;
		lastWord = "";
		if (code == '"'.code) {
			final end = doubleQuoted(index + 1);
			if (end < 0) {
				return "an unterminated string";
			}
			copy(end);
			previous = Value;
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
			previous = Value;
			return null;
		}
		if (code == "~".code && next == "/".code) {
			final end = regularExpression(index + 2);
			if (end < 0) {
				return "an unterminated or invalid regular expression";
			}
			copy(end);
			previous = Value;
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
			if (wasMetadata > 0 || previous.match(MetaDot)) {
				// `@:markup "..."` and `@markup` hand a string to the markup parser, which reads its value after its escapes.
				if ((wasMetadata == 2 && HaxeLineComments.isBuildMetadata(word)) || (wasMetadata > 0 && word == "markup")) {
					macros = true;
				}
				previous = MetaName;
			} else if (previous.match(Dot)) {
				// A field name, which may be a keyword (`x.new`): an expression ends with it.
				previous = Value;
			} else if (previous.match(Word) && wordBefore == "function") {
				// A keyword is no function name (`function new` is): never take one for a name, after which `<` is no markup.
				if (HaxeLineComments.isNamedKeyword(word)) {
					return "a keyword right after function";
				}
				previous = DeclaredName;
			} else if (code >= "A".code && code <= "Z".code) {
				previous = Value;
			} else {
				previous = Word;
			}
			lastWord = previous.match(Word) ? word : "";
			return null;
		}
		if (isDigit(code)) {
			// A number, up to `...` (`0...n`, an interval, after which an expression starts).
			var end = index + 1;
			while (end < length
				&& (isIdentifierPart(at(end)) || (at(end) == ".".code && (end + 1 >= length || at(end + 1) != ".".code)))) {
				end++;
			}
			copy(end);
			previous = Value;
			return null;
		}
		if (code > 0x7e || code < 0x20) {
			return "a character outside printable ASCII";
		}
		// Punctuation and operators, one character at a time, except `<`.
		switch (code) {
			case "@".code:
				metadata = 1;
				previous = Other;
			case ":".code:
				metadata = wasMetadata == 1 ? 2 : 0;
				previous = wasMetadata == 1 ? Other : Colon;
			case ".".code:
				// A dotted metadata name goes on after the dot (`@:a.b`); a second dot makes `...`.
				previous = previous.match(MetaName) ? MetaDot : index > 0 && at(index - 1) == ".".code ? Other : Dot;
			case "(".code:
				parentheses.push(switch previous {
					case Word: HaxeLineComments.isParenthesizedHead(wordBefore) ? Other : Value;
					case DeclaredName: Other;
					case MetaName | MetaDot | Dot | Closing | Colon | Unknown: Unknown;
					case Value | BraceClose | Other: Value;
				});
				previous = Other;
			case ")".code:
				final closed = parentheses.pop();
				if (closed == null) {
					return "an unbalanced )";
				}
				previous = closed;
			case "]".code:
				previous = Value;
			case "}".code:
				previous = BraceClose;
			case ">".code:
				final before = index > 0 ? at(index - 1) : -1;
				previous = before == "-".code || before == "=".code ? Colon : Closing;
			case "<".code:
				if (next == "<".code || next == "=".code) {
					// `<<`, `<<=` and `<=` are other tokens than `<`, never markup.
					copy(index + 2);
					previous = Other;
					return null;
				}
				final markupStarts:Null<Bool> = switch previous {
					case Value | DeclaredName: false;
					case Word if (HaxeLineComments.isExpressionKeyword(wordBefore)): true;
					case Word if (HaxeLineComments.isValueKeyword(wordBefore)): false;
					case Other | Colon: true;
					case Word | MetaName | MetaDot | Dot | Closing | BraceClose | Unknown: null;
				};
				if (markupStarts == null) {
					return "a < that could be a comparison or open inline markup";
				}
				if (markupStarts) {
					final end = markup(index);
					if (end == -2) {
						return "a markup tag name with a character outside ASCII";
					}
					if (end < 0) {
						return "markup that does not end";
					}
					copy(end);
					previous = Other;
					return null;
				}
				previous = Other;
			case "`".code | "\\".code:
				return "a character Haxe does not accept here";
			case _:
				previous = Other;
		}
		copy(index + 1);
		return null;
	}

	/**
		The index after the inline markup whose `<` is at `start`, read as
		Haxe's lexer reads it (lexer.ml, lex_xml and not_xml): the name after
		the `<` (possibly empty) gives the opening `<name` and the closing
		`</name>`; each `<name` of the same name opens one more level, `/>`
		closes one when it comes before any other tag after such a `<name`
		(or the first one), and the markup ends at the closing tag, or the
		`/>`, that leaves no level open. Every other character is text,
		quotes and braces too. -1 when it does not end, -2 when a tag name
		meets a character outside ASCII.
	**/
	function markup(start:Int):Int {
		final name = xmlName(start + 1);
		if (name == null) {
			return -2;
		}
		final openTag = "<" + name;
		final closeTag = "</" + name + ">";
		var depth = 0;
		var inOpen = name.length > 0;
		var position = start + 1 + name.length;
		while (position < length) {
			final code = at(position);
			if (code == "<".code) {
				if (position + 1 < length && at(position + 1) == "/".code) {
					final closing = xmlName(position + 2);
					if (closing == null) {
						return -2;
					}
					final after = position + 2 + closing.length;
					if (after < length && at(after) == ">".code) {
						position = after + 1;
						if ("</" + closing + ">" == closeTag) {
							if (depth == 0) {
								return ended(start, position);
							}
							depth--;
						}
						inOpen = false;
						continue;
					}
				}
				// Every other `<` starts a tag, whose name may be empty (`</x` without `>` too: `<` and an empty name).
				final opening = xmlName(position + 1);
				if (opening == null) {
					return -2;
				}
				position += 1 + opening.length;
				if ("<" + opening == openTag) {
					depth++;
					inOpen = true;
				} else {
					inOpen = false;
				}
				continue;
			}
			if (code == "/".code && position + 1 < length && at(position + 1) == ">".code) {
				position += 2;
				if (inOpen) {
					depth--;
					if (depth < 0) {
						return ended(start, position);
					}
				}
				inOpen = false;
				continue;
			}
			// Text, line breaks, and a `/` or `>` on its own leave the state as it is.
			position++;
		}
		return -1;
	}

	/**
		`end`, the index after the markup that starts at `start`. The markup
		parser types the expressions in it, so a macro named there counts.
	**/
	function ended(start:Int, end:Int):Int {
		if (HaxeLineComments.namesMacro(source.substring(start, end))) {
			macros = true;
		}
		return end;
	}

	/**
		The markup name that starts at `position` (lexer.ml, xml_name),
		possibly empty, or null when a character outside ASCII follows its
		ASCII part: Haxe takes many such letters into names, and this scan
		does not.
	**/
	function xmlName(position:Int):Null<String> {
		var end = position;
		if (end < length && isXmlNameStart(at(end))) {
			end++;
			while (end < length && (isXmlNameStart(at(end)) || isDigit(at(end)) || at(end) == "-".code || at(end) == ".".code)) {
				end++;
			}
		}
		return end < length && at(end) > 0x7e ? null : source.substring(position, end);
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

	static inline function isXmlNameStart(code:Int):Bool {
		return isIdentifierStart(code) || code == "$".code || code == ":".code;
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
