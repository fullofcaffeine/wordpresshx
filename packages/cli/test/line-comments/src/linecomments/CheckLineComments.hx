package linecomments;

import wordpresshx.cli.project.development.HaxeLineComments;

/**
	HaxeLineComments.scan against hand-written expectations. Each case gives
	a Haxe source and either the source without the text of its line
	comments, or that the scan must refuse to classify it (wphx dev then
	builds as usual). The expectations follow Haxe 4.3.7's lexer
	(src/syntax/lexer.ml): `//` up to `\n` or `\r` is a comment outside
	strings, regular expressions, block comments and inline markup.

	Run from packages/cli:

		haxe -cp src -cp test/line-comments/src -main linecomments.CheckLineComments --interp
**/
class CheckLineComments {
	static var failures = 0;

	static function main():Void {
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

		// `<` after a value is a comparison or type parameters.
		stripped("var m:Map<String, Array<Int>> = new Map(); // c", "var m:Map<String, Array<Int>> = new Map(); //");
		stripped("if (o.a < b && f() < 2 && x[0] < y && 1 < z && \"a\" < s && this < t && null < n) {} // c",
			"if (o.a < b && f() < 2 && x[0] < y && 1 < z && \"a\" < s && this < t && null < n) {} //");
		stripped("a << 2; a <= b; a <<= 1; // c", "a << 2; a <= b; a <<= 1; //");
		stripped("function f<T>(x:Null<T>):Array<T> { return [x]; } // c", "function f<T>(x:Null<T>):Array<T> { return [x]; } //");
		stripped("final total = (a + b) < limit; // c", "final total = (a + b) < limit; //");
		stripped("class Box<T> { var value:Null<T>; } // c", "class Box<T> { var value:Null<T>; } //");

		stripped("var m = new haxe.ds.StringMap<Int>(); // c", "var m = new haxe.ds.StringMap<Int>(); //");
		stripped("x = foo(y) < z; // c", "x = foo(y) < z; //");
		stripped("x = LIMIT<y; // a constant", "x = LIMIT<y; //");
		stripped("x = o.a < -1; // c", "x = o.a < -1; //");
		// After a lowercase word, which may be a keyword that the scan does not name, `<` is refused, also before a space.
		unclassified("x = a < -1;", "a < after a variable");
		unclassified("while (i < n) i++;", "a < after a loop variable");

		// A `<` right before a name after a lowercase word is refused: the word may be a keyword (they are all lowercase).
		unclassified("x = a<b;", "a < right before a name after a variable");
		// After the `)` of a call no expression starts, so `<` is a comparison.
		stripped("x = foo(y)<z; // c", "x = foo(y)<z; //");
		unclassified("x = foo <b>// x</b>;", "markup after a lowercase word");
		unclassified("x = a <1;", "a < right before a digit after a variable");
		unclassified("x = foo <!-- // c -->;", "an HTML comment, which tink_hxx accepts, after a lowercase word");
		unclassified("function <T>(x:T) return x;", "type parameters after function");
		// A metadata name is no `function` keyword: the next word is no declared name, and markup after `return` stays text.
		stripped("@function return <p>Chef says // zero</p>; // c", "@function return <p>Chef says // zero</p>; //");
		stripped("@:function return <p>Chef says // zero</p>; // c", "@:function return <p>Chef says // zero</p>; //");
		stripped("@:a.function return <p>Chef says // zero</p>; // c", "@:a.function return <p>Chef says // zero</p>; //");
		stripped("@function(1) return <p>Chef says // zero</p>; // c", "@function(1) return <p>Chef says // zero</p>; //");
		stripped("x.function return <p>// zero</p>; // c", "x.function return <p>// zero</p>; //");
		unclassified("function return <p>// zero</p>;", "a keyword right after function");
		stripped("function new<T>() {} // c", "function new<T>() {} //");
		stripped("final ok = f(x) < 2 && g() < y; // c", "final ok = f(x) < 2 && g() < y; //");
		stripped("x = s.length < 3 && a.b<c; // c", "x = s.length < 3 && a.b<c; //");
		stripped("x = y.in<z; // a keyword as a field name", "x = y.in<z; //");
		// `switch` takes an expression, whose parentheses are its own: `<` after them is a comparison.
		stripped("switch (a) < b {} // c", "switch (a) < b {} //");
		stripped("final x = c ? a : b; // c", "final x = c ? a : b; //");

		// `<` where Haxe's parser certainly starts an expression opens inline markup, whose text is kept: `//` in it is text.
		stripped("return <div>http://example.com</div>; // c", "return <div>http://example.com</div>; //");
		stripped("throw <b>// x</b>; // c", "throw <b>// x</b>; //");
		stripped("y = else <b>// x</b>;", "y = else <b>// x</b>;");
		stripped("do <b/> while (x); try <b/> catch (e:E) <i/>;", "do <b/> while (x); try <b/> catch (e:E) <i/>;");
		stripped("for (x in <b/>) {} switch <b/> {} x = inline <b/>;", "for (x in <b/>) {} switch <b/> {} x = inline <b/>;");
		stripped("f(<b>// x</b>); x = [<b/>, <i/>]; // c", "f(<b>// x</b>); x = [<b/>, <i/>]; //");
		stripped("x = <b/>; if (x) <b/>; while (x) <b/>; // c", "x = <b/>; if (x) <b/>; while (x) <b/>; //");
		stripped("for (i in 0...3) <b/>; x = 0...<b/>; // c", "for (i in 0...3) <b/>; x = 0...<b/>; //");
		stripped("function f() <b/>; static function F() <b>// y</b>;", "function f() <b/>; static function F() <b>// y</b>;");
		stripped("case A: <b/>; x = c ? <a/> : <b/>; // c", "case A: <b/>; x = c ? <a/> : <b/>; //");
		stripped("xs.map(x -> <li>// {x}</li>); [k => <b/>]; // c", "xs.map(x -> <li>// {x}</li>); [k => <b/>]; //");
		stripped("[for (p in ps) <li>{p}</li>]; // c", "[for (p in ps) <li>{p}</li>]; //");
		stripped("{ <a/> <b/> } // markup after markup, in a block", "{ <a/> <b/> } //");
		stripped("x = <a b={c // d\n}/>; // e", "x = <a b={c // d\n}/>; //");
		stripped("x = <p>Café // ü</p>; // c", "x = <p>Café // ü</p>; //");
		stripped("x = <a href=\"#top\">t</a>; // c", "x = <a href=\"#top\">t</a>; //");
		stripped("final b = <$x> // hi </$x>; // c", "final b = <$x> // hi </$x>; //");
		// Nested tags of the same name, and `/>` right after the first tag or one of its name.
		stripped("x = <div><div>// a</div>// b</div>; // c", "x = <div><div>// a</div>// b</div>; //");
		stripped("x = <div><div/>// a</div>; // c", "x = <div><div/>// a</div>; //");
		stripped("x = <a><b/>// t</a>; // c", "x = <a><b/>// t</a>; //");
		stripped("x = <a/>\"// s\"; // c", "x = <a/>\"// s\"; //");
		// An empty name: `<>`, or `<` before anything else; it ends at `</>`, and each `<` without a name opens a level.
		stripped("return <>// a</>; // c", "return <>// a</>; //");
		stripped("final a = < // hi </>; // c", "final a = < // hi </>; //");
		stripped("x = <>a</x b</></>; // c", "x = <>a</x b</></>; //");
		unclassified("x = <>a</x b</>; // c", "markup with an empty name that a </x without > leaves open");
		// A `/>` inside an attribute's quotes still closes the first tag, as for Haxe's lexer: the rest is code.
		unclassified("x = <a title=\"1/>2\"/>; // c", "a string that the markup's end leaves open");
		unclassified("x = <div>a;", "markup that does not end");
		unclassified("x = <é/>;", "a markup name outside ASCII");
		unclassified("x = <p><ünd/></p>;", "a nested tag name outside ASCII");
		// Markup is read as it is, also when it imports a file (CommentBlindInputs finds that in the raw text, below).
		stripped("x = <div>{import \"card\"}</div>; // c", "x = <div>{import \"card\"}</div>; //");
		// The markup parser types the expressions in markup: a macro named there counts.
		stripped("x = <p>{(null : haxe.macro.MacroType<[G.make()]>)}</p>;", "x = <p>{(null : haxe.macro.MacroType<[G.make()]>)}</p>;", true);
		stripped("x = <p>{MacroType}</p>;", "x = <p>{MacroType}</p>;", true);
		stripped("x = <p a=\"#top\">{b}</p>; // a # in markup is text", "x = <p a=\"#top\">{b}</p>; //");
		// A string that the markup parser reads: its value, after the escapes, could import a file or name a macro.
		stripped("x = @:markup \"<span>{\\x69mport '../s/N.hx'}</span>\";", "x = @:markup \"<span>{\\x69mport '../s/N.hx'}</span>\";", true);
		stripped("x = @:markup \"<p>{(null : MacroType<[G.make()]>)}</p>\";", "x = @:markup \"<p>{(null : MacroType<[G.make()]>)}</p>\";", true);
		stripped("x = @markup '<p/>';", "x = @markup '<p/>';", true);
		stripped("x = BrowserHxx.lower(\"<p/>\");", "x = BrowserHxx.lower(\"<p/>\");", true);
		stripped("x = wordpress.hx.hxx.prototype.ServerHxx.render(\"<p/>\");", "x = wordpress.hx.hxx.prototype.ServerHxx.render(\"<p/>\");", true);
		stripped("x = <p>{BrowserHxx.lower(\"<b/>\")}</p>;", "x = <p>{BrowserHxx.lower(\"<b/>\")}</p>;", true);
		stripped("@:markupClass class A {} // c", "@:markupClass class A {} //");
		stripped("@:a.markup class A {} // c", "@:a.markup class A {} //");
		// Where either could start: refused.
		unclassified("static function f():(String) <b>// x</b>;", "markup or a comparison after a parenthesized return type");
		unclassified("x = a > (b) < c;", "a ( after > that may close type parameters");
		unclassified("@:meta <b/>;", "markup after metadata");
		unclassified("@:meta(1) <b/>;", "markup after metadata with arguments");
		unclassified("x = a > <b/>;", "markup after >");
		unclassified("{ a(); } <b/>;", "markup after a block");
		unclassified("x = new Array<Int>() < y;", "a < after the ( of type parameters");

		// Macros.
		stripped("macro function m() {} // c", "macro function m() {} //", true);
		stripped("class A { static macro function m() return macro 1; }", "class A { static macro function m() return macro 1; }", true);
		stripped("@:build(B.build()) class A {}", "@:build(B.build()) class A {}", true);
		stripped("@:autoBuild(B.b()) interface I {}", "@:autoBuild(B.b()) interface I {}", true);
		stripped("@:genericBuild(B.b()) class G<T> {}", "@:genericBuild(B.b()) class G<T> {}", true);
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
		unclassified("a);", "an unbalanced )");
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
		same("return <p>a</p>; // x", "return <p>a</p>; // y");
		different("return <p>// a</p>;", "return <p>// b</p>;");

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
