package reflaxe.php.tests;

import haxe.crypto.Sha256;
import haxe.io.Bytes;
import haxe.io.Path;
import reflaxe.php.compiler.PhpArtifactLayout;
import reflaxe.php.compiler.PhpGeneratedOutputOwner;
import reflaxe.php.compiler.PhpGeneratedOutputOwner.PhpOwnedGeneratedFile;
import reflaxe.php.compiler.PhpModulePlan;
import reflaxe.php.compiler.PhpModulePlan.PhpModuleNode;
import reflaxe.php.compiler.PhpTargetProfile;
import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpFunction;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpSourceFile;
import reflaxe.php.ir.PhpSourceKind;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import reflaxe.php.map.PhpRangeMapConfig;
import reflaxe.php.map.PhpRangeMapWriter;
import reflaxe.php.print.PhpPrinter;
import eval.luv.File.FileSync;
import eval.luv.Pid;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

/** Neutral regression fixture for the extracted PHP IR and printer. **/
class PrinterTest {
	static final printer = new PhpPrinter();

	static function main():Void {
		testExpressions();
		testOperatorPrecedence();
		testArrayAlignment();
		testStatements();
		testClassShapes();
		testFileDeclarationsAndSourceRanges();
		testExactSourceCorrelation();
		testBodySourceCorrelation();
		testFailClosedNamesAndOperators();
		testCompilerArtifactPlanning();
		testGeneratedOutputOwnership();
		testOverlappingPublishes();
		testOutputLock();
		writeExecutableFixture();
		Sys.println("reflaxe.php printer tests passed");
	}

	static function testExpressions():Void {
		assertEquals("$value['key']", printer.printExpr(PhpArrayRead(PhpVar("value"), PhpString("key"))), "array read");
		assertEquals("$value[0]", printer.printExpr(PhpArrayRead(PhpVar("value"), PhpInt(0))), "array read by a constant index");
		assertEquals("$value[ $index ]", printer.printExpr(PhpArrayRead(PhpVar("value"), PhpVar("index"))), "array read by a variable index");
		assertEquals("$factory->$className", printer.printExpr(PhpDynamicObjectProperty(PhpVar("factory"), PhpVar("className"))), "dynamic property");
		assertEquals("new Vendor\\Package\\Value( 'item' )", printer.printExpr(PhpNew("Vendor\\Package\\Value", [PhpString("item")])), "qualified constructor");
		assertEquals("static function ($value) {\n\treturn (string) $value;\n}",
			printer.printExpr(PhpStaticClosure(["value"], [PhpReturn(PhpCastString(PhpVar("value")))])), "static closure");
		assertEquals("\"line\\nnext\"", printer.printExpr(PhpString("line\nnext")), "escaped multiline string");
		assertEquals("\"cost \\$value\\n\"", printer.printExpr(PhpString("cost $value\n")), "escaped PHP interpolation");
		assertEquals("function (int $value) use (&$prefix): string {\n\treturn $prefix . (string) $value;\n}",
			printer.printExpr(PhpClosure([PhpParameter.named(id("value"), PhpIntType)], [new PhpClosureCapture(id("prefix"), true)],
				[PhpReturn(PhpBinop(".", PhpVar("prefix"), PhpCastString(PhpVar("value"))))], false, PhpStringType)),
			"typed closure");
		assertEquals("array( Scaler::class, 'double' )", printer.printExpr(PhpCallableArray(PhpClassConst("Scaler", "class"), id("double"))), "callable array");
		assertEquals("( $left || $right )", printer.printExpr(PhpParenthesized(PhpBinop("||", PhpVar("left"), PhpVar("right")))), "parenthesized expression");
		assertEquals("- ( $left + $right )", printer.printExpr(PhpNegate(PhpParenthesized(PhpBinop("+", PhpVar("left"), PhpVar("right"))))),
			"numeric negation");
		assertEquals("$left % $right", printer.printExpr(PhpBinop("%", PhpVar("left"), PhpVar("right"))), "integer remainder");
		assertEquals("require __DIR__ . '/classmap.php'",
			printer.printExpr(PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/classmap.php")), false)), "required data projection");
		assertEquals("require_once __DIR__ . '/autoload.php'",
			printer.printExpr(PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/autoload.php")), true)), "required-once projection");
	}

	/**
		Expected text is written from the PHP manual's precedence table, not
		taken from printer output. Each tree must read back unchanged in PHP.
	**/
	static function testOperatorPrecedence():Void {
		final a = PhpVar("a");
		final b = PhpVar("b");
		final c = PhpVar("c");
		assertEquals("! ( $a !== $b )", printer.printExpr(PhpNot(PhpBinop("!==", a, b))), "negated inequality");
		assertEquals("! ( \\strcmp( $a, $b ) < 0 )", printer.printExpr(PhpNot(PhpBinop("<", PhpFunctionCall("\\strcmp", [a, b]), PhpInt(0)))),
			"negated comparison");
		assertEquals("! $a && $b", printer.printExpr(PhpBinop("&&", PhpNot(a), b)), "negation binds tighter than &&");
		assertEquals("! $a instanceof Foo", printer.printExpr(PhpNot(PhpInstanceOf(a, "Foo"))), "instanceof binds tighter than negation");
		assertEquals("4 * ( 5 % 3 )", printer.printExpr(PhpBinop("*", PhpInt(4), PhpBinop("%", PhpInt(5), PhpInt(3)))), "remainder grouped right of product");
		assertEquals("4 * 5 % 3", printer.printExpr(PhpBinop("%", PhpBinop("*", PhpInt(4), PhpInt(5)), PhpInt(3))), "left-associative product");
		assertEquals("$a - ( $b - $c )", printer.printExpr(PhpBinop("-", a, PhpBinop("-", b, c))), "grouped right difference");
		assertEquals("$a - $b - $c", printer.printExpr(PhpBinop("-", PhpBinop("-", a, b), c)), "left-associative difference");
		assertEquals("$a + $b * $c", printer.printExpr(PhpBinop("+", a, PhpBinop("*", b, c))), "tighter right operand");
		assertEquals("( $a + $b ) * $c", printer.printExpr(PhpBinop("*", PhpBinop("+", a, b), c)), "looser left operand");
		assertEquals("'n=' . ( $a + $b )", printer.printExpr(PhpBinop(".", PhpString("n="), PhpBinop("+", a, b))), "concatenation mixed with sum");
		assertEquals("( $a << $b ) . $c", printer.printExpr(PhpBinop(".", PhpBinop("<<", a, b), c)), "concatenation mixed with shift");
		assertEquals("'a' . $b . $c", printer.printExpr(PhpBinop(".", PhpBinop(".", PhpString("a"), b), c)), "chained concatenation");
		assertEquals("( $a == $b ) == $c", printer.printExpr(PhpBinop("==", PhpBinop("==", a, b), c)), "equality does not associate");
		assertEquals("(int) ( $a / $b )", printer.printExpr(PhpCastInt(PhpBinop("/", a, b))), "integer conversion of a quotient");
		assertEquals("- ( $a + $b )", printer.printExpr(PhpNegate(PhpBinop("+", a, b))), "negated sum");
		assertEquals("( $a ? $b : $c ) ? $a : $b", printer.printExpr(PhpTernary(PhpTernary(a, b, c), a, b)), "nested ternary condition");
		assertEquals("$a ?? $b ?? $c", printer.printExpr(PhpNullCoalesce(a, PhpNullCoalesce(b, c))), "right-associative null coalescing");
		assertEquals("( $a ?? $b ) ?? $c", printer.printExpr(PhpNullCoalesce(PhpNullCoalesce(a, b), c)), "grouped left null coalescing");
		assertEquals("( new Foo() )->run()", printer.printExpr(PhpMethodCall(PhpNew("Foo", []), "run", [])), "method call on a new object");
		assertEquals("( $a ?? $b )->run()", printer.printExpr(PhpMethodCall(PhpNullCoalesce(a, b), "run", [])), "method call on an expression");
	}

	/** A key whose arrow would pass column 60 takes one space and does not move the other arrows. **/
	static function testArrayAlignment():Void {
		final long = StringTools.rpad("", "k", 53);
		assertEquals("return array(\n\t'a'  => 1,\n\t'" + long + "' => 2,\n\t'bb' => 3,\n);",
			printer.printStatement(PhpReturn(PhpLongArray([entry("a", PhpInt(1)), entry(long, PhpInt(2)), entry("bb", PhpInt(3))]))), "a long array key");
		final fits = long.substr(1);
		assertEquals("return array(\n\t'a'" + StringTools.rpad("", " ", 51) + " => 1,\n\t'" + fits + "' => 2,\n);",
			printer.printStatement(PhpReturn(PhpLongArray([entry("a", PhpInt(1)), entry(fits, PhpInt(2))]))), "the longest aligned array key");
	}

	static function testStatements():Void {
		assertEquals("if ( $ready ) {\n\treturn true;\n} else {\n\treturn false;\n}",
			printer.printStatement(PhpIfElse(PhpVar("ready"), [PhpReturn(PhpBool(true))], [PhpReturn(PhpBool(false))])), "if/else");
		assertEquals("\tif ( $a ) {\n\t\treturn 1;\n\t} elseif ( $b ) {\n\t\treturn 2;\n\t} else {\n\t\treturn 3;\n\t}",
			printer.printStatement(PhpIfElse(PhpVar("a"), [PhpReturn(PhpInt(1))], [PhpIfElse(PhpVar("b"), [PhpReturn(PhpInt(2))], [PhpReturn(PhpInt(3))])]), 1),
			"an else branch that is only an if");
		assertEquals("if ( $a ) {\n\treturn 1;\n} else {\n\tif ( $b ) {\n\t\treturn 2;\n\t}\n\treturn 3;\n}",
			printer.printStatement(PhpIfElse(PhpVar("a"), [PhpReturn(PhpInt(1))], [PhpIf(PhpVar("b"), [PhpReturn(PhpInt(2))]), PhpReturn(PhpInt(3))])),
			"an else branch that starts with an if");
		assertEquals("try {\n\tthrow new RuntimeException( 'nope' );\n} catch ( RuntimeException $error ) {\n\treturn null;\n}",
			printer.printStatement(PhpTryCatch([PhpThrow(PhpNew("RuntimeException", [PhpString("nope")]))], "RuntimeException", "error", [PhpReturn(PhpNull)])),
			"try/catch");
		assertEquals("list( $left, $right ) = $pair;", printer.printStatement(PhpListAssign(["left", "right"], PhpVar("pair"))), "list assignment");
		assertEquals("while ( $ready ) {\n\tbreak;\n}", printer.printStatement(PhpWhile(PhpVar("ready"), [PhpBreak])), "while loop");
		assertEquals("do {\n\tcontinue;\n} while ( $ready );", printer.printStatement(PhpDoWhile([PhpContinue], PhpVar("ready"))), "do-while loop");
		assertEquals("for ( $index = 0; $index < $count; ++$index ) {\n\t$text .= $index;\n}",
			printer.printStatement(PhpFor(PhpAssignExpr(PhpVar("index"), PhpInt(0)), PhpBinop("<", PhpVar("index"), PhpVar("count")),
				PhpPreIncrement(PhpVar("index")), [PhpAppendText(PhpVar("text"), PhpVar("index"))])),
			"for loop that appends text");
		assertEquals("\t/* translators: %1$s is a book title. */", printer.printStatement(PhpComment("translators: %1$s is a book title."), 1),
			"extractor-visible comment");
	}

	static function testFileDeclarationsAndSourceRanges():Void {
		final declarations = fixtureDeclarations();
		final callerOwnedDeclarations = [declarations.functionDeclaration, declarations.classDeclaration];
		final file = new PhpFile("generated/native-boundary.php", PhpQualifiedName.relative("Fixture\\NativeBoundary"), true, callerOwnedDeclarations);
		callerOwnedDeclarations.resize(0);
		file.declarations.resize(0);
		final reversed = new PhpFile("generated/native-boundary.php", PhpQualifiedName.relative("Fixture\\NativeBoundary"), true,
			[declarations.classDeclaration, declarations.functionDeclaration]);
		final rendered = printer.printFile(file);
		final renderedAgain = printer.printFile(reversed);
		assertEquals(rendered.source, renderedAgain.source, "declaration order determinism");
		assertEquals("class:Fixture\\NativeBoundary\\Scaler", rendered.declarationAt(0).stableName, "stable class name");
		assertEquals("function:Fixture\\NativeBoundary\\mutate", rendered.declarationAt(1).stableName, "stable function name");
		assertEquals("src/fixtures/NativeBoundary.hx", rendered.declarationAt(0).source.file, "class source file");
		assertEquals("20", Std.string(rendered.declarationAt(0).source.startLine), "class source line");
		assertEquals("5", Std.string(rendered.declarationAt(1).source.startLine), "function source line");
		final renderedLines = rendered.source.split("\n");
		assertEquals("class Scaler {", renderedLines[rendered.declarationAt(0).generatedStartLine - 1], "class generated range");
		assertEquals("function mutate(array &$values, callable $callback): array {", renderedLines[rendered.declarationAt(1).generatedStartLine - 1],
			"function generated range");
	}

	static function testClassShapes():Void {
		final source = PhpSourceRange.at("src/fixtures/ClassShapes.hx", 1, 1, 12, 2);
		final interfaceMethod = new PhpMethod(PhpPublic, false, false, id("run"), [PhpParameter.named(id("value"), PhpStringType)], source, PhpStringType);
		final interfaceDeclaration = new PhpClass(PhpClassKindInterface, id("Contract"), source, null, [], [], [interfaceMethod]);
		assertEquals("interface Contract {\n\tpublic function run(string $value): string;\n}",
			printer.printDeclaration(PhpClassDeclaration(interfaceDeclaration)), "interface declaration");

		final traitMethod = new PhpMethod(PhpProtected, false, false, id("label"), [], source, PhpStringType, [PhpReturn(PhpVar("label"))]);
		final traitDeclaration = new PhpClass(PhpClassKindTrait, id("Helper"), source, null, [], [
			new PhpProperty(PhpProtected, false, id("label"), PhpString("generic"), PhpStringType)
		], [traitMethod]);
		assertEquals("trait Helper {\n\tprotected string $label = 'generic';\n\n\tprotected function label(): string {\n\t\treturn $label;\n\t}\n}",
			printer.printDeclaration(PhpClassDeclaration(traitDeclaration)), "trait declaration");

		final documented = new PhpMethod(PhpPublic, true, false, id("resolve"), [PhpParameter.named(id("values"), PhpArrayType)], source, null, [], null,
			new PhpMethodDoc("Resolve typed values.", [
				new PhpDocParameter(id("values"), PhpDocType.array(PhpDocType.string(), PhpDocType.mixed()), "Values keyed by stable name.")
			], PhpDocType.union([
				PhpDocType.named(PhpQualifiedName.parse("\\RuntimeException")),
				PhpDocType.string()
				]), "The resolved value or failure."));
		assertEquals("/**\n * Resolve typed values.\n *\n * @param array<string, mixed> $values Values keyed by stable name.\n * @return \\RuntimeException|string The resolved value or failure.\n */\npublic static function resolve(array $values) {\n}",
			printer.printDeclaration(PhpClassDeclaration(new PhpClass(PhpClassKindClass, id("Documented"), source, null, [], [], [documented])))
				.split("\n")
				.slice(1, -1)
				.map(line -> StringTools.startsWith(line, "\t") ? line.substr(1) : line)
				.join("\n"),
			"typed PHPDoc method");
		assertThrows(() -> PhpDocType.union([PhpDocType.string(), PhpDocType.string()]), "duplicate PHPDoc union type");
		assertEquals("array{count: int, done: bool, title: string}", PhpDocType.shape([
			{key: id("title"), type: PhpDocType.string()},
			{key: id("count"), type: PhpDocType.integer()},
			{key: id("done"), type: PhpDocType.boolean()}
		]).render(), "PHPDoc array shape keys in name order");
		assertThrows(() -> PhpDocType.shape([]), "empty PHPDoc array shape");
		assertThrows(() -> PhpDocType.shape([
			{key: id("title"), type: PhpDocType.string()},
			{key: id("title"), type: PhpDocType.integer()}
		]), "duplicate PHPDoc array shape key");
		assertThrows(() -> new PhpMethodDoc("bad\nsummary", []), "multiline PHPDoc summary");
		assertThrows(() -> new PhpMethod(PhpPublic, true, false, id("invalidDoc"), [], source, null, [], null,
			new PhpMethodDoc("Invalid parameter.", [new PhpDocParameter(id("missing"), PhpDocType.string(), "Missing value.")])),
			"unknown documented method parameter");
	}

	static function testExactSourceCorrelation():Void {
		final unicodePositions = new PhpSourceFile("source:unicode-position", "project", "test/fixtures/UnicodePosition.hx", PhpHaxeSource, "a→🚀b");
		assertEquals("0", Std.string(unicodePositions.byteOffsetForCharacterOffset(0)), "character position at UTF-8 start");
		assertEquals("1", Std.string(unicodePositions.byteOffsetForCharacterOffset(1)), "character position after ASCII");
		assertEquals("4", Std.string(unicodePositions.byteOffsetForCharacterOffset(2)), "character position after three-byte scalar");
		assertEquals("8", Std.string(unicodePositions.byteOffsetForCharacterOffset(3)), "character position after four-byte scalar");
		assertEquals("9", Std.string(unicodePositions.byteOffsetForCharacterOffset(4)), "character position at UTF-8 end");
		assertThrows(() -> unicodePositions.byteOffsetForCharacterOffset(5), "out-of-bounds character position");

		final content = File.getContent("test/fixtures/SourceFixture.hx");
		final sourceFile = new PhpSourceFile("source:fixture", "project", "test/fixtures/SourceFixture.hx", PhpHaxeSource, content);
		final classSource = exactDelimited(sourceFile, "class SourceFixture", content.length);
		final methodStart = content.indexOf("public static function fail");
		final methodEnd = content.indexOf("\n\t}", methodStart) + 3;
		final methodSource = exactDelimited(sourceFile, "public static function fail", methodEnd);
		final throwSource = exactNeedle(sourceFile, "throw new haxe.Exception(\"mapped café failure: \" + label);");
		final mappedThrow = PhpMapped(PhpThrow(PhpNew("\\RuntimeException", [PhpBinop(".", PhpString("mapped café failure: "), PhpVar("label"))])),
			throwSource, "source-fixture:fail:throw", true);
		final method = new PhpMethod(PhpPublic, true, false, id("fail"), [PhpParameter.named(id("label"), PhpStringType)], methodSource, PhpVoidType,
			[mappedThrow], "source-fixture:fail");
		final declaration = new PhpClass(PhpClassKindClass, id("SourceFixture"), classSource, null, [], [], [method], "source-fixture:class");
		final rendered = printer.printFile(new PhpFile("build/source-correlation-fixture.php", PhpQualifiedName.relative("Fixture\\Correlation"), true,
			[PhpClassDeclaration(declaration)], [PhpExprStmt(PhpStaticCall("SourceFixture", "fail", [PhpString("generic")]))]));
		assertEquals("3", Std.string(rendered.mappingCount), "exact rendered mapping count");
		assertEquals("statement", rendered.mappingAt(2).nodeKind, "statement mapping kind");
		assertEquals("true", Std.string(rendered.mappingAt(2).traceAnchor), "statement trace anchor intent");

		final closureReturn = PhpMapped(PhpReturn(PhpString("mapped")), throwSource, "source-fixture:closure:return", true);
		final closureLocal = PhpMapped(PhpLocal("callback",
			PhpClosure([PhpParameter.named(id("value"), PhpStringType)], [], [closureReturn], true, PhpStringType)), methodSource,
			"source-fixture:closure:local", true);
		final renderedClosure = printer.printFile(new PhpFile("build/closure-correlation-fixture.php", null, true, [], [closureLocal]));
		assertEquals("2", Std.string(renderedClosure.mappingCount), "closure statement mapping count");
		assertEquals("source-fixture:closure:return", renderedClosure.mappingAt(1).id, "closure body mapping identity");
		assertEquals("1", Std.string(renderedClosure.mappingAt(1).structuralDepth), "closure body mapping depth");

		// The elseif's mapping starts at its `if`, after `} else`, and the same return text in both branches maps to its own place.
		final same = (name:String) -> PhpMapped(PhpReturn(PhpInt(1)), throwSource, name, false);
		final elseIfChain = PhpMapped(PhpIfElse(PhpVar("a"), [same("elseif:first")], [
			PhpMapped(PhpIfElse(PhpVar("b"), [same("elseif:second")], [same("elseif:third")]), methodSource, "elseif:inner", false)
		]), methodSource, "elseif:outer", false);
		final renderedElseIf = printer.printFile(new PhpFile("build/elseif-correlation-fixture.php", null, true, [], [elseIfChain]));
		final chainText = "if ( $a ) {\n\treturn 1;\n} elseif ( $b ) {\n\treturn 1;\n} else {\n\treturn 1;\n}";
		final chainStart = renderedElseIf.source.indexOf(chainText);
		final spans = [
			{id: "elseif:outer", start: 0, end: chainText.length},
			{id: "elseif:first", start: chainText.indexOf("return"), end: chainText.indexOf("} elseif") - 1},
			{id: "elseif:inner", start: chainText.indexOf("if ( $b )"), end: chainText.length},
			{id: "elseif:second", start: chainText.indexOf("return", chainText.indexOf("$b")), end: chainText.indexOf("} else {") - 1},
			{id: "elseif:third", start: chainText.lastIndexOf("return"), end: chainText.length - 2}
		];
		assertEquals(Std.string(spans.length), Std.string(renderedElseIf.mappingCount), "elseif mapping count");
		for (index in 0...spans.length) {
			final mapping = renderedElseIf.mappingAt(index);
			assertEquals(spans[index].id + " " + (chainStart + spans[index].start) + "-" + (chainStart + spans[index].end),
				mapping.id
				+ " "
				+ mapping.generatedStartByte
				+ "-"
				+ mapping.generatedEndByte, "elseif mapping span");
		}

		final hash = Sha256.encode("neutral-range-map-fixture").toLowerCase();
		final writer = new PhpRangeMapWriter(new PhpRangeMapConfig("reflaxe.php-range-map.v1", "reflaxe.php.fixture", "0.0.0", hash,
			Sha256.encode(content).toLowerCase()));
		final map = writer.write(rendered);
		assertEquals(map, writer.write(rendered), "exact range-map determinism");
		assertContains(map, '"format":"reflaxe.php-range-map.v1"', "neutral range-map format");
		assertContains(map, '"sha256":"' + sourceFile.sha256 + '"', "source content hash");
		assertContains(map, '"traceAnchors":[{"generatedLine":9,"mappingId":"source-fixture:fail:throw"', "trace anchor mapping");
		assertContains(map,
			'"id":"source-fixture:fail:throw","nodeKind":"statement","origin":{"kind":"haxe-source","semanticNodeId":"source-fixture:fail:throw"',
			"statement mapping identity");
		assertContains(map, '"sourceSpan":{"end":{"columnUtf8":61,"line":5},"endByte":152,"start":{"columnUtf8":2,"line":5}', "UTF-8 source column");
		assertContains(map, '"generatedSpan":{"end":{"columnUtf8":67,"line":9},"endByte":206,"start":{"columnUtf8":2,"line":9}', "UTF-8 generated column");

		final accentCharacter = content.indexOf("é");
		final accentByte = Bytes.ofString(content.substr(0, accentCharacter)).length;
		assertThrows(() -> sourceFile.positionAt(accentByte + 1), "split UTF-8 source offset");
		assertThrows(() -> sourceFile.exactRange(accentByte + 1, accentByte + 2), "split UTF-8 exact range");
		assertThrows(() -> printer.printFile(new PhpFile("build/missing-semantic.php", null, true, [
			PhpClassDeclaration(new PhpClass(PhpClassKindClass, id("MissingSemantic"), classSource))
		])), "exact range without semantic identity");
		assertThrows(() -> printer.printStatement(PhpMapped(PhpMapped(PhpReturnVoid, throwSource, "inner", false), throwSource, "outer", false)),
			"nested statement mapping");

		if (!FileSystem.exists("build")) {
			FileSystem.createDirectory("build");
		}
		File.saveContent("build/source-correlation-fixture.php", rendered.source);
		File.saveContent("build/source-correlation-fixture.php.haxe-map.json", map);
	}

	static function testBodySourceCorrelation():Void {
		final text = "return 1;";
		final source = new PhpSourceFile("source:body", "project", "test/Body.hx", PhpHaxeSource, text);
		final body = [PhpMapped(PhpReturn(PhpInt(1)), exactNeedle(source, text), "body:return", true)];
		final values = PhpFunctionCall("array_map", [PhpStaticClosure(["n"], [PhpReturn(PhpInt(1))]), PhpVar("ns")]);
		final condition = PhpBinop("===", PhpFunctionCall("implode", [PhpString("é"), values]), PhpString("1"));

		// The closure and the body print the same return. Only the body owns this range.
		function check(label:String, statement:PhpStmt, bodyFirst:Bool = false):Void {
			final rendered = printer.printFile(new PhpFile("build/body.php", null, true, [], [statement]));
			final parts = rendered.source.split(text);
			assertEquals("3", Std.string(parts.length), label + " two identical returns");
			final before = bodyFirst ? parts[0] : parts[0] + text + parts[1];
			final start = Bytes.ofString(before).length;
			assertEquals("1", Std.string(rendered.mappingCount), label + " mapping count");
			final mapping = rendered.mappingAt(0);
			assertEquals(Std.string(start), Std.string(mapping.generatedStartByte), label + " body start");
			assertEquals(Std.string(start + text.length), Std.string(mapping.generatedEndByte), label + " body end");
		}

		check("if", PhpIf(condition, body));
		check("elseif", PhpIf(PhpVar("a"), [PhpIfElse(PhpVar("b"), [], [PhpIfElse(condition, body, [])])]));
		check("empty if", PhpIfElse(condition, [], body));
		check("while", PhpWhile(condition, body));
		check("do while", PhpDoWhile(body, condition), true);
		check("for", PhpFor(PhpInt(0), PhpVar("ok"), values, body));
		check("foreach", PhpForeach(values, "value", body));
		check("keyed foreach", PhpForeachKeyValue(values, "key", "value", body));
	}

	static function testFailClosedNamesAndOperators():Void {
		assertThrows(() -> printer.printExpr(PhpVar("value; phpinfo()")), "invalid variable");
		assertThrows(() -> printer.printExpr(PhpFunctionCall("safe(); system", [])), "invalid function name");
		assertThrows(() -> printer.printExpr(PhpBinop("; phpinfo();", PhpInt(1), PhpInt(2))), "invalid operator");
		assertThrows(() -> printer.printExpr(PhpMagicConst("__NOT_MAGIC__")), "invalid magic constant");
		assertThrows(() -> printer.printStatement(PhpComment("unsafe */ comment")), "terminating block comment");
		assertThrows(() -> printer.printStatement(PhpComment("multiline\ncomment")), "multiline block comment");
		assertThrows(() -> PhpIdentifier.named("bad-name"), "invalid structural identifier");
		assertThrows(() -> PhpQualifiedName.parse("Vendor\\\\Value"), "invalid qualified name");
		assertThrows(() -> PhpSourceRange.at("/private/Fixture.hx", 1, 1, 1, 2), "absolute source path");
		assertThrows(() -> PhpSourceRange.at("src/../Fixture.hx", 1, 1, 1, 2), "traversing source path");
		assertThrows(() -> PhpSourceRange.at("file:C:/Fixture.hx", 1, 1, 1, 2), "source URI path");
		assertThrows(() -> PhpSourceRange.at("src/Fixture.hx", 2, 1, 1, 1), "backward source range");
		assertThrows(() -> new PhpFile("../fixture.php"), "unsafe PHP file path");
		assertThrows(() -> PhpParameter.validatedCopy([PhpParameter.named(id("value")), PhpParameter.named(id("value"))]), "duplicate parameters");
		assertThrows(() -> PhpParameter.validatedCopy([
			PhpParameter.named(id("values"), null, false, true),
			PhpParameter.named(id("tail"))
		]), "non-final variadic parameter");
		assertThrows(() -> new PhpProperty(PhpPrivate, false, id("invalid"), null, PhpVoidType), "void property type");
		assertThrows(() -> new PhpProperty(PhpPrivate, false, id("invalid"), null, PhpCallableType), "callable property type");
		final source = PhpSourceRange.at("src/fixtures/Duplicates.hx", 1, 1, 1, 2);
		assertThrows(() -> new PhpClass(PhpClassKindClass, id("DuplicateMethods"), source, null, [], [], [
			new PhpMethod(PhpPublic, false, false, id("render"), [], source, null, []),
			new PhpMethod(PhpPublic, false, false, id("RENDER"), [], source, null, [])
		]), "case-insensitive duplicate methods");
		assertThrows(() -> printer.printFile(new PhpFile("generated/duplicates.php", null, true, [
			PhpClassDeclaration(new PhpClass(PhpClassKindClass, id("Boundary"), source)),
			PhpClassDeclaration(new PhpClass(PhpClassKindInterface, id("BOUNDARY"), source))
		])), "case-insensitive duplicate class-like declarations");
	}

	static function testCompilerArtifactPlanning():Void {
		assertEquals("modules/9_semantics/10_Calculator/10_Calculator.php", PhpArtifactLayout.typePath("semantics.Calculator", "Calculator"),
			"collision-safe module path");
		assertEquals("semantics.Calculator@Calculator", PhpArtifactLayout.typeIdentity("semantics.Calculator", "Calculator"), "module/type identity");
		final calculator = new PhpModuleNode("semantics.Calculator@Calculator", "modules/calculator.php", []);
		final main = new PhpModuleNode("semantics.Main@Main", "modules/main.php", [calculator.identity]);
		final ordered = PhpModulePlan.order([main, calculator]);
		assertEquals("semantics.Calculator@Calculator,semantics.Main@Main", ordered.map(node -> node.identity).join(","),
			"dependency-first callback-independent order");
		assertThrows(() -> PhpModulePlan.order([
			new PhpModuleNode("fixture.Left@Left", "modules/collision.php", []),
			new PhpModuleNode("fixture.Right@Right", "modules/collision.php", [])
		]), "colliding module path");
		assertThrows(() -> PhpModulePlan.order([
			new PhpModuleNode("fixture.Main@Main", "modules/main.php", ["fixture.Missing@Missing"])
		]), "missing module dependency");
		// Left and Right call each other: the files without a cycle come first, then these two by path.
		final cyclic = [
			new PhpModuleNode("fixture.Main@Main", "modules/a-main.php", ["fixture.Alone@Alone"]),
			new PhpModuleNode("fixture.Right@Right", "modules/right.php", ["fixture.Left@Left", "fixture.Helper@Helper"]),
			new PhpModuleNode("fixture.Left@Left", "modules/left.php", ["fixture.Right@Right"]),
			new PhpModuleNode("fixture.Helper@Helper", "modules/z-helper.php", []),
			new PhpModuleNode("fixture.Alone@Alone", "modules/z-alone.php", [])
		];
		final cyclicOrder = "fixture.Alone@Alone,fixture.Main@Main,fixture.Helper@Helper,fixture.Left@Left,fixture.Right@Right";
		assertEquals(cyclicOrder, PhpModulePlan.order(cyclic).map(node -> node.identity).join(","), "order with a cycle");
		cyclic.reverse();
		assertEquals(cyclicOrder, PhpModulePlan.order(cyclic).map(node -> node.identity).join(","), "callback-independent order with a cycle");
		final profile = PhpTargetProfile.parse("php74-modern-v1");
		assertEquals("php74-modern-v1", profile.value(), "exact PHP profile identity");
		if (profile.minimumPhpVersionId() != 70400
			|| profile.minimumIntBits() != 64
			|| !profile.usesStrictTypes()
			|| !profile.usesNativeIntTypes()) {
			throw "php74-modern-v1 policy drifted";
		}
		assertThrows(() -> PhpTargetProfile.parse("php-latest"), "floating PHP profile");
	}

	static function testGeneratedOutputOwnership():Void {
		final root = "build/generated-output-owner-test";
		final interruptedRoot = "build/generated-output-owner-interrupted-test";
		final collisionRoot = "build/generated-output-owner-collision-test";
		for (testRoot in [root, interruptedRoot, collisionRoot]) {
			deleteTree(testRoot);
		}

		final owner = new PhpGeneratedOutputOwner(root);
		owner.publish([
			new PhpOwnedGeneratedFile("modules/alpha.php", "alpha-v1\n"),
			new PhpOwnedGeneratedFile("modules/stale.php", "stale-v1\n")
		]);
		File.saveContent(root + "/user.txt", "unowned\n");
		owner.publish([
			new PhpOwnedGeneratedFile("modules/next.php", "next-v1\n"),
			new PhpOwnedGeneratedFile("modules/alpha.php", "alpha-v2\n")
		]);
		assertEquals("alpha-v2\n", File.getContent(root + "/modules/alpha.php"), "owned update");
		assertEquals("next-v1\n", File.getContent(root + "/modules/next.php"), "owned addition");
		assertEquals("unowned\n", File.getContent(root + "/user.txt"), "unowned preservation");
		if (FileSystem.exists(root + "/modules/stale.php")) {
			throw "stale owned output was not removed";
		}
		final canonicalManifest = File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH);
		owner.publish([
			new PhpOwnedGeneratedFile("modules/alpha.php", "alpha-v2\n"),
			new PhpOwnedGeneratedFile("modules/next.php", "next-v1\n")
		]);
		assertEquals(canonicalManifest, File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH), "canonical ownership manifest");
		File.saveContent(root + "/modules/alpha.php", "locally-modified\n");
		assertThrows(() -> owner.publish([
			new PhpOwnedGeneratedFile("modules/alpha.php", "alpha-v3\n"),
			new PhpOwnedGeneratedFile("modules/next.php", "next-v1\n")
		]), "modified owned output");

		// A publish that stops (killed build or failure) must never leave a tree
		// that blocks the next build. A thrown checkpoint stops publish() where it
		// is without any cleanup, as a killed process would.
		final version2 = [
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-v2\n"),
			new PhpOwnedGeneratedFile("modules/add.php", "add-v1\n")
		];
		final journal = interruptedRoot + "/" + PhpGeneratedOutputOwner.NEXT_MANIFEST_PATH;
		final staging = interruptedRoot + "/" + PhpGeneratedOutputOwner.STAGE_DIRECTORY;

		// Stopped before the commit point: the previous output is untouched.
		final version1Manifest = publishVersion1Fresh(interruptedRoot);
		assertThrows(() -> new PhpGeneratedOutputOwner(interruptedRoot, stopAt("after-staging")).publish(version2), "publish stopped after staging");
		assertEquals("keep-v1\n", File.getContent(interruptedRoot + "/modules/keep.php"), "stopped before commit keeps the old file");
		assertEquals("remove-v1\n", File.getContent(interruptedRoot + "/modules/remove.php"), "stopped before commit keeps the old stale file");
		assertMissing(interruptedRoot + "/modules/add.php", "stopped before commit adds nothing");
		assertEquals(version1Manifest, File.getContent(interruptedRoot + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH),
			"stopped before commit keeps the manifest");
		new PhpGeneratedOutputOwner(interruptedRoot).publish(version2);
		assertEquals("keep-v2\n", File.getContent(interruptedRoot + "/modules/keep.php"), "publish after a stop before commit");
		assertMissing(staging, "staging removed after a stop before commit");

		// Stopped between two renames, then a publish with different files.
		publishVersion1Fresh(interruptedRoot);
		stopBetweenRenames(interruptedRoot, version2);
		new PhpGeneratedOutputOwner(interruptedRoot).publish([new PhpOwnedGeneratedFile("modules/keep.php", "keep-v3\n")]);
		assertEquals("keep-v3\n", File.getContent(interruptedRoot + "/modules/keep.php"), "next publish after interruption");
		assertMissing(interruptedRoot + "/modules/add.php", "file published only by the stopped build is stale");
		assertMissing(interruptedRoot + "/modules/remove.php", "stale file of the previous output removed");
		assertMissing(journal, "journal removed");
		assertMissing(staging, "staging removed");
		assertEquals("unowned\n", File.getContent(interruptedRoot + "/user.txt"), "unowned file preserved through an interrupted publish");

		// Stopped between two renames, then the user deletes a generated file:
		// the next publish regenerates it.
		publishVersion1Fresh(interruptedRoot);
		stopBetweenRenames(interruptedRoot, version2);
		FileSystem.deleteFile(interruptedRoot + "/modules/add.php");
		new PhpGeneratedOutputOwner(interruptedRoot).publish(version2);
		assertEquals("add-v1\n", File.getContent(interruptedRoot + "/modules/add.php"), "deleted file regenerated after interruption");
		assertEquals("keep-v2\n", File.getContent(interruptedRoot + "/modules/keep.php"), "remaining rename completed after interruption");
		assertMissing(journal, "journal removed after regeneration");

		// Stopped between two renames, then a rebuild of the previous files: the
		// stopped build's journal and the file only it published are removed.
		publishVersion1Fresh(interruptedRoot);
		stopBetweenRenames(interruptedRoot, version2);
		new PhpGeneratedOutputOwner(interruptedRoot).publish([
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-v1\n"),
			new PhpOwnedGeneratedFile("modules/remove.php", "remove-v1\n")
		]);
		assertMissing(journal, "journal removed by a rebuild of the previous files");
		assertMissing(interruptedRoot + "/modules/add.php", "file of the stopped build removed by a rebuild of the previous files");
		assertFolderMatchesManifest(interruptedRoot, "rebuild of the previous files after interruption");

		// Stopped between two renames, then the user edits a generated file or a
		// stale one: the next publish refuses instead of overwriting the edit.
		publishVersion1Fresh(interruptedRoot);
		stopBetweenRenames(interruptedRoot, version2);
		File.saveContent(interruptedRoot + "/modules/keep.php", "edited\n");
		assertThrows(() -> new PhpGeneratedOutputOwner(interruptedRoot).publish(version2), "edited owned file after interruption");
		assertEquals("edited\n", File.getContent(interruptedRoot + "/modules/keep.php"), "edit kept after interruption");
		publishVersion1Fresh(interruptedRoot);
		stopBetweenRenames(interruptedRoot, version2);
		File.saveContent(interruptedRoot + "/modules/remove.php", "edited\n");
		assertThrows(() -> new PhpGeneratedOutputOwner(interruptedRoot).publish(version2), "edited stale file after interruption");
		assertEquals("edited\n", File.getContent(interruptedRoot + "/modules/remove.php"), "stale edit kept after interruption");

		// Problems that would only show up while renaming are refused before
		// the commit point, so they cannot leave a journal behind.
		publishVersion1Fresh(interruptedRoot);
		File.saveContent(interruptedRoot + "/lib", "unowned\n");
		assertThrows(() -> new PhpGeneratedOutputOwner(interruptedRoot).publish([new PhpOwnedGeneratedFile("lib/a.php", "a\n")]),
			"generated folder blocked by an unowned file");
		assertMissing(journal, "no journal after a refused folder");
		assertThrows(() -> new PhpGeneratedOutputOwner(interruptedRoot).publish([
			new PhpOwnedGeneratedFile("modules/Foo.php", "upper\n"),
			new PhpOwnedGeneratedFile("modules/foo.php", "lower\n")
		]), "paths that differ only by letter case");
		assertMissing(journal, "no journal after refused letter-case paths");

		FileSystem.createDirectory(collisionRoot + "/modules");
		File.saveContent(collisionRoot + "/modules/collision.php", "user-owned\n");
		assertThrows(() -> new PhpGeneratedOutputOwner(collisionRoot).publish([new PhpOwnedGeneratedFile("modules/collision.php", "generated\n")]),
			"unowned output collision");
		for (testRoot in [root, interruptedRoot, collisionRoot]) {
			deleteTree(testRoot);
		}
	}

	/**
		Two builds that publish into one folder at the same time, as a watch loop
		next to a manual build can. The second build starts while the first one
		is at each step of its publication. The second must be refused before it
		writes anything, the first must finish, and the folder must hold exactly
		the files its manifest records.
	**/
	static function testOverlappingPublishes():Void {
		final root = "build/generated-output-owner-overlap-test";
		final first = [new PhpOwnedGeneratedFile("modules/keep.php", "keep-first\n")];
		final second = [
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-second\n"),
			new PhpOwnedGeneratedFile("modules/remove.php", "remove-v1\n")
		];
		for (step in ["after-staging", "after-journal", "after-switch:modules/keep.php"]) {
			final label = "second build started " + step;
			publishVersion1Fresh(root);
			var firstError = "";
			var secondError = "";
			try {
				new PhpGeneratedOutputOwner(root, checkpoint -> {
					if (checkpoint == step) {
						try {
							new PhpGeneratedOutputOwner(root, null, 0.2).publish(second);
						} catch (error:haxe.Exception) {
							secondError = error.message;
						}
					}
				}).publish(first);
			} catch (error:haxe.Exception) {
				firstError = error.message;
			}
			assertFolderMatchesManifest(root, label);
			assertEquals("", firstError, label + ": first build error");
			assertContains(secondError, "another build is publishing to", label + ": second build refusal");
			assertContains(secondError, "in this process (pid " + Pid.getPid() + ")", label + ": second build refusal");
			assertEquals("keep-first\n", File.getContent(root + "/modules/keep.php"), label + ": first build's file");
			assertMissing(root + "/modules/remove.php", label + ": file the first build removes");
			assertEquals("unowned\n", File.getContent(root + "/user.txt"), label + ": unowned file");
		}
		deleteTree(root);
	}

	/**
		The lock file of another build: one killed while it held the lock, one
		still running, one on another host, and one that cannot be read.
	**/
	static function testOutputLock():Void {
		final root = "build/generated-output-owner-lock-test";
		final lock = root + "/" + PhpGeneratedOutputOwner.LOCK_PATH;
		final version2 = [
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-v2\n"),
			new PhpOwnedGeneratedFile("modules/remove.php", "remove-v1\n")
		];
		final host = lockHostOfThisProcess(root);

		// Killed while it held the lock: its process on this host is gone, so the
		// next build deletes the lock and publishes.
		final killed = new Process("php", ["-r", "exit(0);"]);
		final killedPid = killed.getPid();
		killed.exitCode();
		killed.close();
		publishVersion1Fresh(root);
		File.saveContent(lock, lockContent(killedPid, host));
		new PhpGeneratedOutputOwner(root, null, 5).publish(version2);
		assertEquals("keep-v2\n", File.getContent(root + "/modules/keep.php"), "publish after a killed build's lock");
		assertFolderMatchesManifest(root, "publish after a killed build's lock");
		final entries = FileSystem.readDirectory(root);
		entries.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		assertEquals(".reflaxe.php-owned-files.v1,modules,user.txt", entries.join(","), "nothing left of a killed build's lock");

		// This process's id, but not a lock this process holds now: an earlier
		// publication in a compile server, or an earlier process with the same
		// id, left it. The build deletes it and publishes.
		publishVersion1Fresh(root);
		File.saveContent(lock, lockContent(Pid.getPid(), host));
		new PhpGeneratedOutputOwner(root, null, 5).publish(version2);
		assertFolderMatchesManifest(root, "publish after a lock with this process id");

		// Another build is deleting the same abandoned lock (its marker exists):
		// this build leaves the lock to it.
		publishVersion1Fresh(root);
		File.saveContent(lock, lockContent(killedPid, host));
		final marker = lock + ".abandoned-0123456789abcdef0123456789abcdef";
		File.saveContent(marker, "");
		assertRefused(root, version2, "process " + killedPid + " on " + host, "abandoned lock another build is deleting");
		assertEquals(lockContent(killedPid, host), File.getContent(lock), "abandoned lock another build is deleting is kept");
		FileSystem.deleteFile(marker);

		// A running build takes the lock between the two reads of an abandoned
		// lock: its lock is kept, and this build waits for it.
		final running = Pid.getPPid();
		final runningLock = lockContent(running, host, "fedcba9876543210fedcba9876543210");
		publishVersion1Fresh(root);
		File.saveContent(lock, lockContent(killedPid, host));
		assertRefused(root, version2, "process " + running + " on " + host, "lock taken while an abandoned lock is deleted", checkpoint -> {
			if (checkpoint == "lock-abandoned") {
				File.saveContent(lock, runningLock);
			}
		});
		assertEquals(runningLock, File.getContent(lock), "lock taken while an abandoned lock is deleted is kept");

		// Still running (the process that started this test): the build waits,
		// then fails without writing anything and names the other build.
		publishVersion1Fresh(root);
		File.saveContent(lock, lockContent(running, host));
		assertRefused(root, version2, "process " + running + " on " + host, "a running build's lock");
		assertEquals(lockContent(running, host), File.getContent(lock), "a running build's lock is kept");

		// An unchanged rebuild only reads, so it does not wait for the lock.
		new PhpGeneratedOutputOwner(root, null, 0).publish([
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-v1\n"),
			new PhpOwnedGeneratedFile("modules/remove.php", "remove-v1\n")
		]);
		assertEquals(lockContent(running, host), File.getContent(lock), "an unchanged rebuild leaves the lock alone");

		// The running build finishes while this one waits: this one publishes.
		var waits = 0;
		new PhpGeneratedOutputOwner(root, checkpoint -> {
			if (checkpoint == "lock-busy") {
				waits++;
				if (waits == 2) {
					FileSystem.deleteFile(lock);
				}
			}
		}, 5).publish(version2);
		assertEquals("2", Std.string(waits), "waits for a running build");
		assertEquals("keep-v2\n", File.getContent(root + "/modules/keep.php"), "publish after waiting");
		assertFolderMatchesManifest(root, "publish after waiting");

		// The lock is replaced while this build publishes (someone deleted it and
		// another build took it): this build leaves the other build's lock.
		publishVersion1Fresh(root);
		new PhpGeneratedOutputOwner(root, checkpoint -> {
			if (checkpoint == "after-staging") {
				File.saveContent(lock, lockContent(running, host));
			}
		}).publish(version2);
		assertEquals(lockContent(running, host), File.getContent(lock), "another build's lock survives this build's release");

		// Whether a build on another host still runs cannot be checked, and an
		// unreadable lock names no build: neither is deleted automatically.
		for (unchecked in [
			{label: "lock from another host", content: lockContent(killedPid, "another-host.invalid")},
			{label: "unreadable lock", content: ""}
		]) {
			publishVersion1Fresh(root);
			File.saveContent(lock, unchecked.content);
			assertRefused(root, version2, "", unchecked.label);
			assertEquals(unchecked.content, File.getContent(lock), unchecked.label + " is kept");
		}

		// A dangling link where the lock file belongs cannot be created or read:
		// the build still stops at the end of its wait.
		publishVersion1Fresh(root);
		if (!FileSync.symlink("missing-target", lock).isOk()) {
			throw "cannot create the dangling lock link";
		}
		assertRefused(root, version2, "", "dangling lock link");
		FileSync.unlink(lock);
		deleteTree(root);
	}

	/** The host this process records in its lock file, read from a real publication. **/
	static function lockHostOfThisProcess(root:String):String {
		var host = "";
		deleteTree(root);
		new PhpGeneratedOutputOwner(root, checkpoint -> {
			if (checkpoint == "after-staging") {
				final lines = File.getContent(root + "/" + PhpGeneratedOutputOwner.LOCK_PATH).split("\n");
				assertEquals("reflaxe.php-lock.v1", lines[0], "lock file header");
				final fields = lines[1].split("\t");
				assertEquals(Std.string(Pid.getPid()), fields[0], "lock file names this process");
				host = fields[1];
			}
		}).publish([new PhpOwnedGeneratedFile("probe.php", "probe\n")]);
		if (host.length == 0) {
			throw "lock file names no host";
		}
		return host;
	}

	static function lockContent(pid:Int, host:String, token:String = "0123456789abcdef0123456789abcdef"):String {
		return "reflaxe.php-lock.v1\n" + pid + "\t" + host + "\t" + token + "\n";
	}

	/** A publish into a locked root fails after a short wait, names the lock file, and changes nothing. **/
	static function assertRefused(root:String, files:Array<PhpOwnedGeneratedFile>, holder:String, label:String, ?fault:(checkpoint:String) -> Void):Void {
		final manifest = File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH);
		var message = "";
		try {
			new PhpGeneratedOutputOwner(root, fault, 0.2).publish(files);
		} catch (error:haxe.Exception) {
			message = error.message;
		}
		assertContains(message, "another build is publishing to", label);
		assertContains(message, holder, label);
		assertContains(message, "delete " + FileSystem.absolutePath(root + "/" + PhpGeneratedOutputOwner.LOCK_PATH), label);
		assertEquals("keep-v1\n", File.getContent(root + "/modules/keep.php"), label + ": refused build changed a file");
		assertEquals(manifest, File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH), label + ": refused build changed the manifest");
		assertMissing(root + "/" + PhpGeneratedOutputOwner.STAGE_DIRECTORY, label + ": refused build staged files");
	}

	/** Every file the ownership manifest records exists with the recorded bytes, and no unfinished publication is left. **/
	static function assertFolderMatchesManifest(root:String, label:String):Void {
		final lines = File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH).split("\n");
		assertEquals("reflaxe.php-owned-files.v1", lines[0], label + ": manifest header");
		for (index in 1...lines.length - 1) {
			final fields = lines[index].split("\t");
			final path = root + "/" + fields[2];
			if (!FileSystem.exists(path)) {
				throw label + ": the manifest records " + fields[2] + " but the file is missing";
			}
			assertEquals(fields[0], Sha256.make(File.getBytes(path)).toHex().toLowerCase(), label + ": bytes of " + fields[2]);
		}
		assertMissing(root + "/" + PhpGeneratedOutputOwner.NEXT_MANIFEST_PATH, label + ": journal of an unfinished publication");
		assertMissing(root + "/" + PhpGeneratedOutputOwner.STAGE_DIRECTORY, label + ": staging folder");
		assertMissing(root + "/" + PhpGeneratedOutputOwner.LOCK_PATH, label + ": lock");
	}

	static function publishVersion1(root:String):String {
		new PhpGeneratedOutputOwner(root).publish([
			new PhpOwnedGeneratedFile("modules/keep.php", "keep-v1\n"),
			new PhpOwnedGeneratedFile("modules/remove.php", "remove-v1\n")
		]);
		File.saveContent(root + "/user.txt", "unowned\n");
		return File.getContent(root + "/" + PhpGeneratedOutputOwner.MANIFEST_PATH);
	}

	static function publishVersion1Fresh(root:String):String {
		deleteTree(root);
		return publishVersion1(root);
	}

	/** Leave the state of a build killed after its first rename: add.php is new, keep.php is still old. **/
	static function stopBetweenRenames(root:String, files:Array<PhpOwnedGeneratedFile>):Void {
		assertThrows(() -> new PhpGeneratedOutputOwner(root, stopAt("after-switch:modules/add.php")).publish(files), "publish stopped between renames");
		assertEquals("add-v1\n", File.getContent(root + "/modules/add.php"), "first rename happened");
		assertEquals("keep-v1\n", File.getContent(root + "/modules/keep.php"), "second rename did not happen");
		if (!FileSystem.exists(root + "/" + PhpGeneratedOutputOwner.NEXT_MANIFEST_PATH)) {
			throw "a publish stopped after its commit point left no journal";
		}
		assertMissing(root + "/" + PhpGeneratedOutputOwner.LOCK_PATH, "a publish that fails releases its lock");
	}

	static function stopAt(name:String):(checkpoint:String) -> Void {
		return checkpoint -> {
			if (checkpoint == name) {
				throw "publish stopped at " + name;
			}
		};
	}

	static function assertMissing(path:String, label:String):Void {
		if (FileSystem.exists(path)) {
			throw label + ": " + path + " still exists";
		}
	}

	static function writeExecutableFixture():Void {
		final declarations = fixtureDeclarations();
		final statements:Array<PhpStmt> = [
			PhpLocal("values", PhpLongArray([item(PhpInt(1)), item(PhpInt(2)), item(PhpInt(3))])),
			PhpLocal("callback", PhpCallableArray(PhpClassConst("Scaler", "class"), id("double"))),
			PhpLocal("result", PhpFunctionCall("mutate", [PhpVar("values"), PhpVar("callback")])),
			PhpLocal("errorLabel", PhpString("none")),
			PhpTryCatch([PhpThrow(PhpNew("\\RuntimeException", [PhpString("expected")]))], "\\RuntimeException", "error",
				[PhpAssign(PhpVar("errorLabel"), PhpFunctionCall("get_class", [PhpVar("error")]))]),
			PhpLocal("payload", PhpLongArray([
				entry("total", PhpFunctionCall("array_sum", [PhpVar("result")])),
				entry("count", PhpFunctionCall("count", [PhpVar("values")])),
				entry("error", PhpVar("errorLabel")),
				entry("label", PhpString("generic"))
			])),
			PhpEcho(PhpFunctionCall("json_encode", [PhpVar("payload"), PhpConst("JSON_UNESCAPED_SLASHES")])),
			PhpEcho(PhpString("\n"))
		];
		final rendered = printer.printFile(new PhpFile("build/generic-printer-fixture.php", PhpQualifiedName.relative("Fixture\\NativeBoundary"), true,
			[declarations.functionDeclaration, declarations.classDeclaration], statements));
		final source = rendered.source;
		final expected = "<?php\n\ndeclare(strict_types=1);\n\nnamespace Fixture\\NativeBoundary;\n\n"
			+ "class Scaler {\n\tpublic static function double(int $value): int {\n\t\treturn $value * 2;\n\t}\n}\n\n"
			+ "function mutate(array &$values, callable $callback): array {\n\t$alias = &$values;\n\t$alias[] = $callback( 4 );\n\treturn $values;\n}\n\n"
			+ "$values = array(\n\t1,\n\t2,\n\t3,\n);\n"
			+ "$callback = array( Scaler::class, 'double' );\n"
			+ "$result = mutate( $values, $callback );\n"
			+ "$errorLabel = 'none';\n"
			+ "try {\n\tthrow new \\RuntimeException( 'expected' );\n} catch ( \\RuntimeException $error ) {\n\t$errorLabel = get_class( $error );\n}\n"
			+ "$payload = array(\n\t'total' => array_sum( $result ),\n\t'count' => count( $values ),\n\t'error' => $errorLabel,\n\t'label' => 'generic',\n);\n"
			+ "echo json_encode( $payload, JSON_UNESCAPED_SLASHES );\n"
			+ "echo \"\\n\";\n";
		assertEquals(expected, source, "executable fixture snapshot");

		if (!FileSystem.exists("build")) {
			FileSystem.createDirectory("build");
		}
		File.saveContent("build/generic-printer-fixture.php", source);
	}

	static function fixtureDeclarations():{functionDeclaration:PhpDeclaration, classDeclaration:PhpDeclaration} {
		final functionSource = PhpSourceRange.at("src/fixtures/NativeBoundary.hx", 5, 1, 12, 2);
		final classSource = PhpSourceRange.at("src/fixtures/NativeBoundary.hx", 20, 1, 28, 2);
		final methodSource = PhpSourceRange.at("src/fixtures/NativeBoundary.hx", 21, 2, 23, 3);
		final functionDeclaration = PhpFunctionDeclaration(new PhpFunction(false, id("mutate"), [
			PhpParameter.named(id("values"), PhpArrayType, true),
			PhpParameter.named(id("callback"), PhpCallableType)
		], [
			PhpAssign(PhpVar("alias"), PhpReference(PhpVar("values"))),
			PhpAssign(PhpArrayAppend(PhpVar("alias")), PhpInvoke(PhpVar("callback"), [PhpInt(4)])),
			PhpReturn(PhpVar("values"))
		], functionSource, PhpArrayType));
		final classDeclaration = PhpClassDeclaration(new PhpClass(PhpClassKindClass, id("Scaler"), classSource, null, [], [], [
			new PhpMethod(PhpPublic, true, false, id("double"), [PhpParameter.named(id("value"), PhpIntType)], methodSource, PhpIntType,
				[PhpReturn(PhpBinop("*", PhpVar("value"), PhpInt(2)))])
		]));
		return {functionDeclaration: functionDeclaration, classDeclaration: classDeclaration};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}

	static function exactNeedle(source:PhpSourceFile, needle:String):PhpSourceRange {
		final start = source.content.indexOf(needle);
		if (start < 0 || source.content.indexOf(needle, start + needle.length) >= 0) {
			throw "fixture needle must occur exactly once: " + needle;
		}
		final startByte = Bytes.ofString(source.content.substr(0, start)).length;
		return source.exactRange(startByte, startByte + Bytes.ofString(needle).length);
	}

	static function exactDelimited(source:PhpSourceFile, startNeedle:String, endCharacter:Int):PhpSourceRange {
		final start = source.content.indexOf(startNeedle);
		if (start < 0 || endCharacter <= start || endCharacter > source.content.length) {
			throw "fixture exact delimiter is invalid: " + startNeedle;
		}
		return source.exactRange(Bytes.ofString(source.content.substr(0, start)).length, Bytes.ofString(source.content.substr(0, endCharacter)).length);
	}

	static function item(value:PhpExpr):PhpArrayEntry {
		return {key: null, value: value};
	}

	static function entry(key:String, value:PhpExpr):PhpArrayEntry {
		return {key: PhpString(key), value: value};
	}

	static function assertEquals(expected:String, actual:String, label:String):Void {
		if (expected != actual) {
			throw label + " mismatch\nexpected:\n" + expected + "\nactual:\n" + actual;
		}
	}

	static function assertContains(value:String, expected:String, label:String):Void {
		if (value.indexOf(expected) < 0) {
			throw label + " missing\nexpected fragment:\n" + expected + "\nactual:\n" + value;
		}
	}

	static function assertThrows<T>(run:() -> T, label:String):Void {
		var threw = false;
		try {
			run();
		} catch (_:haxe.Exception) {
			threw = true;
		}
		if (!threw) {
			throw label + " did not fail closed";
		}
	}

	static function deleteTree(path:String):Void {
		if (!FileSystem.exists(path)) {
			return;
		}
		if (!FileSystem.isDirectory(path)) {
			FileSystem.deleteFile(path);
			return;
		}
		for (entry in FileSystem.readDirectory(path)) {
			deleteTree(Path.join([path, entry]));
		}
		FileSystem.deleteDirectory(path);
	}
}
