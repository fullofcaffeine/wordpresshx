package wordpresshx.cli.project.development;

/** What `HaxeLineComments.scan` found in one Haxe source file. */
enum HaxeCommentScan {
	/**
		`withoutLineComments` is the source with the text of every line
		comment removed: each `//` and the line break after it stay, so every
		other token keeps its line and column. `macros` says whether the file
		declares a macro (the `macro` keyword) or applies a build macro
		(`@:build`, `@:autoBuild`, `@:genericBuild`).
	**/
	Scanned(withoutLineComments:String, macros:Bool);

	/** The scan cannot tell with certainty where every line comment is; `reason` says why. */
	Unclassified(reason:String);
}

/** The kind of the last token that is not a comment, for telling `<` (a comparison or type parameters) from inline markup. */
private enum Previous {
	/** An identifier that starts with a capital letter (a type or a constant), a literal, `]`, or a `)` closing an expression. */
	Value;

	/** An identifier that starts with a lowercase letter or `_`: a variable, or one of Haxe's keywords, which are all lowercase. */
	Word;

	/** The name of a function in its declaration (`function name`), which type parameters may follow. */
	DeclaredName;

	/** The name of a metadata entry (`@name`, `@:name`, and its dotted parts). */
	MetaName;

	/** A `.` right after a metadata name: the next identifier continues the name. */
	MetaDot;

	/** `>`, which can close type parameters before a declaration's arguments (`function f<T>(`). */
	Closing;

	/** `:` outside metadata, after which a parenthesized type may follow (`function f():(String)`). */
	Colon;

	/** Every other operator or punctuation, and the start of the file. */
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
	hold strings of its own), regular expressions (`~/.../`) and block
	comments, whose text it keeps. Whatever it cannot classify with
	certainty makes the file Unclassified, and wphx dev then builds it as
	usual:

	- a `#` directive (`#if`, `#line`, `#error`...), or a `#!` header;
	- a `<` that could open inline markup, which Haxe lexes as text (in
	  which `//` is no comment). Markup starts with a `<` where an
	  expression starts (lexer.ml, lex_xml; its name may be empty or start
	  with `$`). A `<` is accepted where no expression starts: after an
	  identifier with a capital letter (a type, as in `Array<Int>`), a
	  literal, `]`, a `)` that closes a parenthesized expression, or the name
	  of a function being declared. After any other token but a lowercase
	  word it is refused. A lowercase word may be a variable (`i < n`) or a
	  keyword (`return`); after it, `<` is accepted unless a name can follow
	  it directly. These rules are extra caution, not the guarantee: they
	  leave open at least a keyword followed by markup with an empty name.
	  The guarantee is that such a file cannot build: Haxe refuses markup
	  that no macro processes ("Markup literals must be processed by a
	  macro"), and no compile that CommentBlindInputs stands for runs one
	  (the editor and markup compiles, where HXX is processed, are
	  excluded);
	- a line break made of a lone `\r`;
	- a `/` inside the code of a `${...}` interpolation;
	- an unterminated string, block comment or regular expression, an
	  unbalanced `)`, a character outside ASCII, or a control character,
	  outside strings and comments.
**/
class HaxeLineComments {
	static final BUILD_METADATA = ["build", "autoBuild", "genericBuild"];

	/** The keywords after whose parenthesized part an expression starts: `if (c) e`, `function (x) e`... */
	public static final PARENTHESIZED_HEADS = ["if", "while", "for", "switch", "catch", "function"];

	public static function scan(source:String):HaxeCommentScan {
		return new LineCommentScanner(source).run();
	}

	public static inline function isBuildMetadata(word:String):Bool {
		return BUILD_METADATA.indexOf(word) >= 0;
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

	/** The last identifier, while it is the last token (empty otherwise): `function` makes the next one a declared name. */
	var lastWord = "";

	/** For each open `(`: whether its `)` ends a value (a call or a parenthesized expression). */
	final parentheses:Array<Bool> = [];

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
			if (wasMetadata > 0 || previous.match(MetaDot)) {
				if (wasMetadata == 2 && HaxeLineComments.isBuildMetadata(word)) {
					macros = true;
				}
				previous = MetaName;
			} else if (wordBefore == "function") {
				previous = DeclaredName;
			} else if (code >= "A".code && code <= "Z".code) {
				previous = Value;
			} else {
				if (word == "macro") {
					macros = true;
				}
				previous = Word;
			}
			lastWord = word;
			return null;
		}
		if (isDigit(code)) {
			var end = index + 1;
			while (end < length && (isIdentifierPart(at(end)) || at(end) == ".".code)) {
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
				// A dotted metadata name goes on after the dot (`@:a.b`).
				previous = previous.match(MetaName) ? MetaDot : Other;
			case "(".code:
				// It closes to a value after a value or an operator (a call, or a parenthesized expression), and after a word
				// unless the word is a keyword whose parentheses an expression follows (`if (c) <b/>`).
				parentheses.push(switch previous {
					case Word: HaxeLineComments.PARENTHESIZED_HEADS.indexOf(wordBefore) < 0;
					case MetaName | MetaDot | DeclaredName | Closing | Colon: false;
					case Value | Other: true;
				});
				previous = Other;
			case ")".code:
				if (parentheses.length == 0) {
					return "an unbalanced )";
				}
				previous = parentheses.pop() ? Value : Other;
			case "]".code:
				previous = Value;
			case ">".code:
				previous = Closing;
			case "<".code:
				if (next == "<".code || next == "=".code) {
					// `<<`, `<<=` and `<=` are other tokens than `<`, never markup.
					copy(index + 2);
					previous = Other;
					return null;
				}
				switch previous {
					case Value | DeclaredName:
					case Word if (!startsMarkupName(next)):
					case _:
						return "a < that could open inline markup";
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

	/** Whether `code`, right after a `<`, could start the name of a markup element (lexer.ml, xml_name) or a fragment (`<>`). */
	static function startsMarkupName(code:Int):Bool {
		return isIdentifierPart(code) || code == ">".code || code == ":".code || code == ".".code || code == "/".code || code == "-".code || code == "$".code;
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
