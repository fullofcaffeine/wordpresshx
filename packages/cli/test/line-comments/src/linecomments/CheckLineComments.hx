package linecomments;

import wordpresshx.cli.project.development.HaxeLineComments;

/**
	HaxeLineComments.scan against hand-written expectations. Each case gives
	a Haxe source and either the source without the text of its line
	comments, or that the scan must refuse to classify it (wphx dev then
	builds as usual). The expectations follow Haxe 4.3.7's lexer
	(src/syntax/lexer.ml): `//` up to `\n` or `\r` is a comment outside
	strings, regular expressions and block comments; a file that could hold
	inline markup, in which `//` is text, is refused.

	Run from packages/cli:

		haxe -cp src -cp test/line-comments/src -main linecomments.CheckLineComments --interp
**/
class CheckLineComments {
	static var failures = 0;

	static function main():Void {
		final builtWith:String = haxe.macro.Compiler.getDefine("haxe");
		if (builtWith != HaxeLineComments.AUDITED_HAXE) {
			failures++;
			Sys.println('wphx is built with Haxe $builtWith, but the comment scan was compared with Haxe ${HaxeLineComments.AUDITED_HAXE}. '
				+ 'Compare HaxeLineComments with src/syntax/lexer.ml (token, comment, string, string2, code_string, regexp, not_xml, lex_xml) and '
				+ 'parser.ml of Haxe $builtWith, then set HaxeLineComments.AUDITED_HAXE.');
		}

		// Line comments: the text goes, `//` and the line break stay.
		stripped("a; // note\nb;", "a; //\nb;");
		stripped("a; // note at the end of the file, without a line break", "a; //");
		stripped("// only a comment", "//");
		stripped("//", "//");
		stripped("a; // one\r\nb; // two\r\n", "a; //\r\nb; //\r\n");
		unclassified("a; // one\rb;", "a lone \\r, a line break for Haxe but not for WordPress.hx's sourceLocation");
		unclassified("a; // one\r", "a lone \\r at the end");
		stripped("a; // it's \"quoted\" and has a ' quote\nb;", "a; //\nb;");
		stripped("a; // /* not a block comment\nb;", "a; //\nb;");
		stripped("a; //// four slashes\n", "a; //\n");
		stripped("x = a / b; // division, then a comment", "x = a / b; //");
		stripped("x /= 2; // c", "x /= 2; //");

		// Double-quoted strings, with // inside, escaped quotes and backslashes.
		stripped("var u = \"http://example.com/a\"; // c", "var u = \"http://example.com/a\"; //");
		stripped("var s = \"say \\\"hi\\\" // not a comment\"; // c", "var s = \"say \\\"hi\\\" // not a comment\"; //");
		stripped("var s = \"a\\\\\"; // c", "var s = \"a\\\\\"; //");
		stripped("var s = \"one\n// still the string\ntwo\"; // c", "var s = \"one\n// still the string\ntwo\"; //");
		stripped("var s = \"it's\"; // c", "var s = \"it's\"; //");

		// Single-quoted strings, with interpolation.
		stripped("var u = 'http://example.com'; // c", "var u = 'http://example.com'; //");
		stripped("var s = 'it\\'s // no comment'; // c", "var s = 'it\\'s // no comment'; //");
		stripped("var s = 'a \\\\'; // c", "var s = 'a \\\\'; //");
		stripped("var s = 'say \"hi\" // here'; // c", "var s = 'say \"hi\" // here'; //");
		stripped("var s = '$$ and \\${ not code // text'; // c", "var s = '$$ and \\${ not code // text'; //");
		stripped("var s = 'cost: $'; // c", "var s = 'cost: $'; //");
		stripped("var s = 'v $name // text'; // c", "var s = 'v $name // text'; //");
		stripped("var s = '${ {a: \"}\"}.a } // text ${ f('x // y') }'; // c", "var s = '${ {a: \"}\"}.a } // text ${ f('x // y') }'; //");
		stripped("var s = '${ g({b: {c: 1}}) } and ${ '${ 'deep // x' }' }'; // c", "var s = '${ g({b: {c: 1}}) } and ${ '${ 'deep // x' }' }'; //");
		stripped("var s = 'one\n// still the string\ntwo'; // c", "var s = 'one\n// still the string\ntwo'; //");
		unclassified("var s = '${ a / b }';", "a / in interpolated code");
		unclassified("var s = '${ a // b }';", "a comment in interpolated code");
		unclassified("var s = '${ a /* b */ }';", "a block comment in interpolated code");
		unclassified("var s = '${ a ';", "an interpolation that does not end");

		// Regular expressions.
		stripped("var r = ~/a\\/\\/b/g; // c", "var r = ~/a\\/\\/b/g; //");
		stripped("var r = ~/https?:\\/\\/[a-z]+/i; // c", "var r = ~/https?:\\/\\/[a-z]+/i; //");
		stripped("var r = ~/\\\\/gimsu; // c", "var r = ~/\\\\/gimsu; //");
		stripped("var r = ~/'\"/; // c", "var r = ~/'\"/; //");
		unclassified("var r = ~/abc\n/;", "a regular expression across a line break");
		unclassified("var r = ~/abc", "an unterminated regular expression");
		unclassified("var r = ~/a/x;", "an option Haxe refuses");

		// Block and documentation comments are kept as they are.
		stripped("a; /* x // y */ b; // z", "a; /* x // y */ b; //");
		stripped("/** doc // x */\nclass A {} // z", "/** doc // x */\nclass A {} //");
		stripped("/**/ a; // z", "/**/ a; //");
		stripped("a; /*\n// inside\n*/ b;", "a; /*\n// inside\n*/ b;");
		unclassified("a; /* x", "an unterminated block comment");
		unclassified("a; /*/ x", "a block comment that does not end");

		// Unterminated strings.
		unclassified("var s = \"abc", "an unterminated double-quoted string");
		unclassified("var s = \"abc\\\"", "a double-quoted string that ends in an escaped quote");
		unclassified("var s = 'abc", "an unterminated single-quoted string");

		// Directives and headers.
		unclassified("#if php\na();\n#end", "conditional compilation");
		unclassified("a(); #line 10\n", "#line");
		unclassified("#!/usr/bin/env haxe\nclass A {}", "a #! header");

		// A comparison: a `<` that no markup can start with (a space, a digit, `(`, `-`...), and `<<`, `<=`, `<<=`.
		stripped("if (o.a < b && f() < 2 && x[0] < y && 1 < z && \"a\" < s && i < n) {} // c",
			"if (o.a < b && f() < 2 && x[0] < y && 1 < z && \"a\" < s && i < n) {} //");
		stripped("a << 2; a <= b; a <<= 1; x = a < -1; x = a<1; x = a<(b); // c", "a << 2; a <= b; a <<= 1; x = a < -1; x = a<1; x = a<(b); //");
		stripped("while (i < n) i++; return x < 3; // c", "while (i < n) i++; return x < 3; //");
		// A `<` followed by what can start a markup element (a letter, `_`, `$`, `:`, `/`, `>`) is refused wherever it is: the file
		// stands for its bytes. Type parameters look the same.
		unclassified("var m:Map<String, Array<Int>> = new Map();", "type parameters");
		unclassified("function f<T>(x:T) return x;", "type parameters of a function");
		unclassified("x = a<b;", "a < right before a letter");
		unclassified("x = <_x/>;", "a < right before _");
		unclassified("final b = <$x>hi</$x>;", "a < right before $");
		unclassified("x = <:a/>;", "a < right before :");
		unclassified("x = </p>;", "a < right before /");
		unclassified("return <>a</p>;", "a < right before >");
		unclassified("return <div>http://example.com</div>;", "markup after return");
		unclassified("x = <p>Café // ü</p>;", "markup with text outside ASCII");
		unclassified("x = <é/>;", "a markup name outside ASCII");
		// The same after a call, where an earlier scan read `<` as a comparison.
		unclassified("x = f()<b;", "a < right before a letter after a call");
		unclassified("x = f()<_b;", "a < right before _ after a call");
		unclassified("x = f()<$b;", "a < right before $ after a call");
		unclassified("x = f()<:b;", "a < right before : after a call");
		unclassified("x = f()</p;", "a < right before / after a call");
		unclassified("x = f()<>b;", "a < right before > after a call");
		// Markup with an empty name (`<` and a space) ends only at `</>`: a file with that text is refused, also in a string.
		unclassified("final a = < // hi </>;", "markup with an empty name");
		unclassified("final s = \"</>\"; x = a < b;", "the text </> in a string");
		stripped("final a = < // hi; // c", "final a = < //");
		// The stale publishes that four review rounds found, each in a file that is refused now.
		unclassified("x = <p>{import \"../snippets/Note.hx\"}</p>;", "round 1: markup that imports a file");
		unclassified("x = <p>{MacroType}</p>;", "round 1: a macro named in markup");
		unclassified("@function return <p>Chef says // zero</p>;", "round 3: markup after metadata named function");
		unclassified("@:function return <p>Chef says // zero</p>;", "round 3: markup after @:function");
		unclassified("@:a.function return <p>Chef says // zero</p>;", "round 3: markup after @:a.function");
		unclassified("return if (c) throw 1else <p>Chef // zero\n</p>;", "round 4: markup after a number and else without a space");
		unclassified("x = 1in <p>// zero</p>;", "round 4: 1in");
		unclassified("x = 1.0else <p>// zero</p>;", "round 4: 1.0else");
		unclassified("x = 0x1in <p>// zero</p>;", "round 4: 0x1in");
		// A string that the markup parser reads (round 2): its value, after the escapes, could import a file or name a macro.
		stripped("x = @:markup \"<span>{\\x69mport '../s/N.hx'}</span>\";", "x = @:markup \"<span>{\\x69mport '../s/N.hx'}</span>\";", true);
		stripped("x = @:markup \"<p>{(null : MacroType<[G.make()]>)}</p>\";", "x = @:markup \"<p>{(null : MacroType<[G.make()]>)}</p>\";", true);
		stripped("x = @markup '<p/>';", "x = @markup '<p/>';", true);
		stripped("x = BrowserHxx.lower(\"<p/>\");", "x = BrowserHxx.lower(\"<p/>\");", true);
		stripped("x = wordpress.hx.hxx.prototype.ServerHxx.render(\"<p/>\");", "x = wordpress.hx.hxx.prototype.ServerHxx.render(\"<p/>\");", true);
		stripped("@:markupClass class A {} // c", "@:markupClass class A {} //");
		stripped("@:a.markup class A {} // c", "@:a.markup class A {} //");
		// Numbers end where Haxe's lexer ends them; an identifier character right after one is refused.
		stripped("x = 1 + 1.5 + 1e5 + 1.5e-3 + 2E+2 + 0xFF + 0x1F_FF + 1_000 + 1i32 + 7u8 + 3f32 + 1.5f64 + .5; // c",
			"x = 1 + 1.5 + 1e5 + 1.5e-3 + 2E+2 + 0xFF + 0x1F_FF + 1_000 + 1i32 + 7u8 + 3f32 + 1.5f64 + .5; //");
		stripped("for (i in 0...n) {} x = 1.foo; // c", "for (i in 0...n) {} x = 1.foo; //");
		unclassified("x = 1else;", "1else: an identifier character right after a number");
		unclassified("x = 1in;", "1in: an identifier character right after a number");
		unclassified("x = 1.0else;", "1.0else: an identifier character right after a number");
		unclassified("x = 1e5else;", "1e5else: an identifier character right after a number");
		unclassified("x = 1i32else;", "1i32else: an identifier character right after a number");
		unclassified("x = 0x1in;", "0x1in: an identifier character right after a number");
		unclassified("x = 0_1;", "0_1: an identifier character right after a number");

		// Macros.
		stripped("macro function m() {} // c", "macro function m() {} //", true);
		stripped("class A { static macro function m() return macro 1; }", "class A { static macro function m() return macro 1; }", true);
		stripped("@:build(B.build()) class A {}", "@:build(B.build()) class A {}", true);
		stripped("@:autoBuild(B.b()) interface I {}", "@:autoBuild(B.b()) interface I {}", true);
		stripped("@:genericBuild(B.b()) class G {}", "@:genericBuild(B.b()) class G {}", true);
		stripped("var s = \"macro @:build\"; // macro @:build(x)", "var s = \"macro @:build\"; //");
		stripped("/* macro @:build(x) */ class A {}", "/* macro @:build(x) */ class A {}");
		stripped("@:structInit final class A { @:label(\"build\") public final build = 1; }",
			"@:structInit final class A { @:label(\"build\") public final build = 1; }");
		stripped("@build class A {} // user metadata, not a build macro", "@build class A {} //");
		stripped("@:pure.build class A {}", "@:pure.build class A {}");
		stripped("var macroName = 1; // c", "var macroName = 1; //");
		stripped("typedef T = haxe.macro.MacroType<[A.b()]>;", "typedef T = haxe.macro.MacroType<[A.b()]>;", true);

		// Characters outside printable ASCII are accepted only in strings and comments.
		stripped("var s = \"é\"; // ü\n", "var s = \"é\"; //\n");
		unclassified("var é = 1;", "a letter outside ASCII");
		unclassified("var a = 1;\u000b", "a control character");
		unclassified("var a = `x`;", "a backtick");

		// What wphx dev compares: two files that differ only in line comments
		// scan to the same text; a new line break, or text moved out of a
		// comment, does not.
		same("x; // a\ny;", "x; // a much longer comment\ny;");
		same("x; // a", "x; // b // c");
		same("x; //\ny;", "x; // now with text\ny;");
		different("x; // a\ny;", "x; // a\n\ny;");
		different("x; // a\ny;", "x; // a\r\ny;");
		different("x; // a b", "x; /* a */ b");
		different("x; // a", "x;");
		different("var s = \"// a\";", "var s = \"// b\";");
		different("/** a */ class A {}", "/** b */ class A {}");
		different("/* a */ x;", "/* b */ x;");

		// The raw-text checks of CommentBlindInputs: a file that the scan cannot classify could hold a macro where it stopped,
		// and a file that imports markup splices another file's text, comments included.
		check("#if could hide a macro", HaxeLineComments.mayHoldMacro("x = a<b;\n#if php\nclass A {}\n#end"));
		check("#elseif too", HaxeLineComments.mayHoldMacro("x = a<b; #elseif(js)"));
		check("a # in text hides none", !HaxeLineComments.mayHoldMacro("var s = \"#fff\"; x = a<b; // see #12 #iffy"));
		check("macro could be one", HaxeLineComments.mayHoldMacro("x = a<b; // macro"));
		check("haxe.macro names one", HaxeLineComments.mayHoldMacro("x = a<b; haxe.macro.Context.error();"));
		check("@ :build names one", HaxeLineComments.mayHoldMacro("@ : build(B.b()) class A {} x = a<b;"));
		check("MacroType names one", HaxeLineComments.mayHoldMacro("x = a<b; typedef T = MacroType<[A.b()]>;"));
		check("@:markup gives a string to the markup parser", HaxeLineComments.mayHoldMacro("x = a<b; y = @:markup \"<p/>\";"));
		check("@markup too", HaxeLineComments.mayHoldMacro("x = a<b; y = @ markup \"<p/>\";"));
		check("BrowserHxx.lower too", HaxeLineComments.mayHoldMacro("x = a<b; y = BrowserHxx.lower(\"<p/>\");"));
		check("markupless is no metadata", !HaxeLineComments.mayHoldMacro("x = a<b; var markupless = 1;"));
		check("plain code holds none", !HaxeLineComments.mayHoldMacro("x = a<b; var macroName = 1; @:keep class A {}"));
		check("{import imports", HaxeLineComments.importsMarkup("<p>{import \"card.hx\"}</p>"));
		check("${import imports", HaxeLineComments.importsMarkup("<p>${import \"card\"}</p>"));
		check("white space before import", HaxeLineComments.importsMarkup("<p>{ \n\timport \"card\"}</p>"));
		check("an HTML comment before import", HaxeLineComments.importsMarkup("<p>{<!-- splice -->import \"card\"}</p>"));
		check("comments and white space before import", HaxeLineComments.importsMarkup("<p>{ <!-- a --> <!-- b\n-->\timport \"card\"}</p>"));
		check("an HTML comment after { without a later import is none", !HaxeLineComments.importsMarkup("import a.B;\n<p>{<!-- note -->x}</p>"));
		// tink_hxx takes `import` as a prefix: `{imported}` starts an import for it too.
		check("{imported} counts", HaxeLineComments.importsMarkup("<p>{imported}</p>"));
		check("an expression is no import", !HaxeLineComments.importsMarkup("<p>{x.importance} {f(import_)}</p>"));

		if (failures > 0) {
			Sys.println(failures + " line-comment check(s) failed");
			Sys.exit(1);
		}
		Sys.println("HaxeLineComments matches the hand-written expectations");
	}

	static function stripped(source:String, expected:String, macros = false):Void {
		switch HaxeLineComments.scan(source) {
			case Scanned(text, found):
				if (text != expected) {
					fail("scan of " + show(source) + " gave " + show(text) + ", expected " + show(expected));
				}
				if (found != macros) {
					fail("scan of " + show(source) + (macros ? " missed its macro" : " reported a macro"));
				}
			case Unclassified(reason):
				fail("scan of " + show(source) + " refused (" + reason + "), expected " + show(expected));
		}
	}

	static function check(name:String, holds:Bool):Void {
		if (!holds) {
			fail(name);
		}
	}

	static function unclassified(source:String, why:String):Void {
		switch HaxeLineComments.scan(source) {
			case Scanned(text, _):
				fail("scan of " + show(source) + " (" + why + ") gave " + show(text) + ", expected a refusal");
			case Unclassified(_):
		}
	}

	static function same(left:String, right:String):Void {
		if (text(left) == null || text(left) != text(right)) {
			fail(show(left) + " and " + show(right) + " should scan to the same text");
		}
	}

	static function different(left:String, right:String):Void {
		if (text(left) == null || text(right) == null || text(left) == text(right)) {
			fail(show(left) + " and " + show(right) + " should scan to different texts");
		}
	}

	static function text(source:String):Null<String> {
		return switch HaxeLineComments.scan(source) {
			case Scanned(value, _): value;
			case Unclassified(_): null;
		};
	}

	static function show(value:String):String {
		return "\"" + StringTools.replace(StringTools.replace(StringTools.replace(value, "\\", "\\\\"), "\n", "\\n"), "\r", "\\r") + "\"";
	}

	static function fail(message:String):Void {
		failures++;
		Sys.println("FAIL: " + message);
	}
}
