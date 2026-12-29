package reflaxe.php.print;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpFunction;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpStableId;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import haxe.io.Bytes;

using StringTools;

/** Deterministic, fail-closed printer for the admitted generic PHP IR. **/
class PhpPrinter {
	static final IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	/**
		The arrows of an array line up, as PHP formatters write them, but a key
		whose arrow would come after this column (with tabs of four) takes one
		space, so that one long key does not push every other value away.
	**/
	static inline final LAST_ALIGNED_COLUMN = 60;

	public function new() {}

	public function printFile(file:PhpFile):PhpRenderedFile {
		if (file == null) {
			throw "PHP printer requires a file";
		}
		final lines = ["<?php"];
		if (file.strictTypes) {
			lines.push("");
			lines.push("declare(strict_types=1);");
		}
		if (file.namespace != null) {
			lines.push("");
			lines.push("namespace " + file.namespace.toString() + ";");
		}

		final declarations = file.declarations.copy();
		declarations.sort((left, right) -> compareText(stableDeclarationName(file, left), stableDeclarationName(file, right)));
		final renderedDeclarations = [];
		final declaredSymbols:Map<String, String> = [];
		for (declaration in declarations) {
			final stableName = stableDeclarationName(file, declaration);
			final symbolIdentity = declarationSymbolIdentity(file, declaration);
			if (declaredSymbols.exists(symbolIdentity)) {
				throw "Duplicate PHP declaration: " + declaredSymbols.get(symbolIdentity) + " and " + stableName;
			}
			declaredSymbols.set(symbolIdentity, stableName);
			lines.push("");
			final startLine = lines.length + 1;
			final rendered = printDeclaration(declaration);
			for (line in rendered.split("\n")) {
				lines.push(line);
			}
			renderedDeclarations.push(new PhpRenderedDeclaration(stableName, declarationSource(declaration), startLine, lines.length));
		}

		if (file.statements.length > 0) {
			lines.push("");
			for (line in printStatements(file.statements).split("\n")) {
				lines.push(line);
			}
		}
		final source = lines.join("\n") + "\n";
		final mappings = collectMappings(file, declarations, renderedDeclarations, source);
		return new PhpRenderedFile(file.path, source, renderedDeclarations, mappings);
	}

	public function printDeclaration(declaration:PhpDeclaration):String {
		return switch (declaration) {
			case PhpFunctionDeclaration(value): printFunction(value);
			case PhpClassDeclaration(value): printClass(value);
		}
	}

	public function printStatements(statements:Array<PhpStmt>, depth:Int = 0):String {
		return statements.map(statement -> printStatement(statement, depth)).join("\n");
	}

	public function printStatement(statement:PhpStmt, depth:Int = 0):String {
		final prefix = tabs(depth);
		return switch (statement) {
			case PhpMapped(inner, source, semanticNodeId, _):
				validateMappedStatement(inner, source, semanticNodeId);
				printStatement(inner, depth);
			case PhpComment(text):
				prefix + "/* " + comment(text) + " */";
			case PhpIf(condition, body):
				prefix
				+ "if ( "
				+ printExpr(condition, depth)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpIfElse(condition, body, elseBody):
				prefix
				+ "if ( "
				+ printExpr(condition, depth)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ (isElseIf(elseBody) ? "} else" + printStatement(elseBody[0], depth).substr(prefix.length) : "} else {\n"
					+ printStatements(elseBody, depth + 1)
					+ "\n"
					+ prefix
					+ "}");
			case PhpFor(init, condition, update, body):
				prefix
				+ "for ( "
				+ printExpr(init, depth)
				+ "; "
				+ printExpr(condition, depth)
				+ "; "
				+ printExpr(update, depth)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpWhile(condition, body):
				prefix
				+ "while ( "
				+ printExpr(condition, depth)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpDoWhile(body, condition):
				prefix
				+ "do {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "} while ( "
				+ printExpr(condition, depth)
				+ " );";
			case PhpForeach(iterable, valueVar, body):
				prefix
				+ "foreach ( "
				+ printExpr(iterable, depth)
				+ " as $"
				+ identifier(valueVar)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpForeachKeyValue(iterable, keyVar, valueVar, body):
				prefix
				+ "foreach ( "
				+ printExpr(iterable, depth)
				+ " as $"
				+ identifier(keyVar)
				+ " => $"
				+ identifier(valueVar)
				+ " ) {\n"
				+ printStatements(body, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpTryCatch(tryBody, catchType, catchVar, catchBody):
				prefix
				+ "try {\n"
				+ printStatements(tryBody, depth + 1)
				+ "\n"
				+ prefix
				+ "} catch ( "
				+ qualifiedName(catchType, "catch type")
				+ " $"
				+ identifier(catchVar)
				+ " ) {\n"
				+ printStatements(catchBody, depth + 1)
				+ "\n"
				+ prefix
				+ "}";
			case PhpAssign(target, value):
				prefix + printExpr(target, depth) + " = " + printExpr(value, depth) + ";";
			case PhpAppendText(target, value):
				prefix + printExpr(target, depth) + " .= " + printExpr(value, depth) + ";";
			case PhpListAssign(names, value):
				prefix
				+ "list( "
				+ names.map(name -> "$" + identifier(name)).join(", ")
				+ " ) = "
				+ printExpr(value, depth)
				+ ";";
			case PhpGlobal(names):
				prefix + "global " + names.map(name -> "$" + identifier(name)).join(", ") + ";";
			case PhpLocal(name, value):
				prefix + "$" + identifier(name) + " = " + printExpr(value, depth) + ";";
			case PhpStaticLocal(name, value):
				prefix + "static $" + identifier(name) + " = " + printExpr(value, depth) + ";";
			case PhpExprStmt(expr):
				prefix + printExpr(expr, depth) + ";";
			case PhpEcho(expr):
				prefix + "echo " + printExpr(expr, depth) + ";";
			case PhpRequireOnce(path):
				prefix + "require_once " + printExpr(path, depth) + ";";
			case PhpReturn(value):
				prefix + "return " + printExpr(value, depth) + ";";
			case PhpReturnVoid:
				prefix + "return;";
			case PhpThrow(value):
				prefix + "throw " + printExpr(value, depth) + ";";
			case PhpUnset(target):
				prefix + "unset( " + printExpr(target, depth) + " );";
			case PhpBreak:
				prefix + "break;";
			case PhpContinue:
				prefix + "continue;";
		}
	}

	/** Whether an else branch holds only another if, which prints as `elseif`. **/
	static function isElseIf(elseBody:Array<PhpStmt>):Bool {
		return switch (elseBody) {
			case [PhpIf(_, _) | PhpIfElse(_, _, _)] | [PhpMapped(PhpIf(_, _) | PhpIfElse(_, _, _), _, _, _)]: true;
			case _: false;
		}
	}

	function collectMappings(file:PhpFile, declarations:Array<PhpDeclaration>, renderedDeclarations:Array<PhpRenderedDeclaration>,
			source:String):Array<PhpRenderedMapping> {
		final mappings:Array<PhpRenderedMapping> = [];
		for (index in 0...declarations.length) {
			final declaration = declarations[index];
			final renderedDeclaration = renderedDeclarations[index];
			final declarationText = printDeclaration(declaration);
			final declarationStartByte = byteOffsetForLine(source, renderedDeclaration.generatedStartLine);
			final declarationEndByte = declarationStartByte + Bytes.ofString(declarationText).length;
			requireGeneratedSlice(source, declarationStartByte, declarationEndByte, declarationText, renderedDeclaration.stableName);
			switch (declaration) {
				case PhpFunctionDeclaration(value):
					addExactMapping(mappings, "declaration", declarationStartByte, declarationEndByte, value.source, value.semanticNodeId, 0, false);
					collectStatementMappings(value.body, 1, declarationText, declarationStartByte, 0, mappings, 1);
				case PhpClassDeclaration(value):
					addExactMapping(mappings, "declaration", declarationStartByte, declarationEndByte, value.source, value.semanticNodeId, 0, false);
					var methodCursor = 0;
					for (method in value.methods) {
						final methodText = printMethod(method, 1);
						final methodCharOffset = declarationText.indexOf(methodText, methodCursor);
						if (methodCharOffset < 0) {
							throw "Could not locate rendered PHP method: " + method.name.value;
						}
						methodCursor = methodCharOffset + methodText.length;
						final methodStartByte = declarationStartByte + byteOffsetAtCharacter(declarationText, methodCharOffset);
						final methodEndByte = methodStartByte + Bytes.ofString(methodText).length;
						addExactMapping(mappings, "member", semanticStartByte(methodText, methodStartByte, 1), methodEndByte, method.source,
							method.semanticNodeId, 1, false);
						final methodBody = method.body;
						if (methodBody != null) {
							collectStatementMappings(methodBody, 2, methodText, methodStartByte, 0, mappings, 2);
						}
					}
			}
		}
		if (file.statements.length > 0) {
			final startCharacter = source.lastIndexOf(printStatements(file.statements));
			if (startCharacter < 0) {
				throw "Could not locate rendered top-level PHP statements";
			}
			collectStatementMappings(file.statements, 0, source.substr(startCharacter), byteOffsetAtCharacter(source, startCharacter), 0, mappings, 0);
		}
		return mappings;
	}

	function collectStatementMappings(statements:Array<PhpStmt>, depth:Int, container:String, containerStartByte:Int, initialCursor:Int,
			mappings:Array<PhpRenderedMapping>, structuralDepth:Int):Int {
		var cursor = initialCursor;
		for (statement in statements) {
			final statementText = printStatement(statement, depth);
			final statementCharOffset = container.indexOf(statementText, cursor);
			if (statementCharOffset < 0) {
				throw "Could not locate rendered PHP statement for exact correlation";
			}
			cursor = statementCharOffset + statementText.length;
			final statementStartByte = containerStartByte + byteOffsetAtCharacter(container, statementCharOffset);
			final statementEndByte = statementStartByte + Bytes.ofString(statementText).length;
			final unwrapped = unwrapMappedStatement(statement);
			if (unwrapped.source != null) {
				addExactMapping(mappings, "statement", semanticStartByte(statementText, statementStartByte, depth), statementEndByte, unwrapped.source,
					unwrapped.semanticNodeId, structuralDepth, unwrapped.traceAnchor);
			}
			collectNestedStatementMappings(unwrapped.statement, depth, statementText, statementStartByte, mappings, structuralDepth + 1);
		}
		return cursor;
	}

	/** Skip inline closures in a header. Their statements can print exactly like the ones in the body. **/
	function afterHeaderExpression(expr:PhpExpr, depth:Int, container:String, cursor:Int = 0):Int {
		final text = printExpr(expr, depth);
		final start = container.indexOf(text, cursor);
		if (start < 0) {
			throw "Could not locate rendered PHP header expression for exact correlation";
		}
		return start + text.length;
	}

	function collectNestedStatementMappings(statement:PhpStmt, depth:Int, container:String, containerStartByte:Int, mappings:Array<PhpRenderedMapping>,
			structuralDepth:Int):Void {
		var cursor = 0;
		switch (statement) {
			case PhpIf(expr, body) | PhpWhile(expr, body) | PhpForeach(expr, _, body) | PhpForeachKeyValue(expr, _, _, body):
				cursor = afterHeaderExpression(expr, depth, container);
				collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpFor(init, condition, update, body):
				cursor = afterHeaderExpression(init, depth, container);
				cursor = afterHeaderExpression(condition, depth, container, cursor);
				cursor = afterHeaderExpression(update, depth, container, cursor);
				collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpDoWhile(body, _):
				collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpIfElse(condition, body, elseBody):
				cursor = afterHeaderExpression(condition, depth, container);
				cursor = collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
				if (isElseIf(elseBody)) {
					collectElseIfMapping(elseBody[0], depth, container, containerStartByte, cursor, mappings, structuralDepth);
				} else {
					collectStatementMappings(elseBody, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
				}
			case PhpTryCatch(tryBody, _, _, catchBody):
				cursor = collectStatementMappings(tryBody, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
				collectStatementMappings(catchBody, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpLocal(_, PhpClosure(_, _, body, _, _)) | PhpStaticLocal(_, PhpClosure(_, _, body, _, _)):
				collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpLocal(_, PhpStaticClosure(_, body)) | PhpStaticLocal(_, PhpStaticClosure(_, body)):
				collectStatementMappings(body, depth + 1, container, containerStartByte, cursor, mappings, structuralDepth);
			case PhpMapped(_, _, _, _):
				throw "Nested PHP mapping wrappers are not admitted";
			case _:
		}
	}

	/** The `if` of an `elseif`: it starts after `else` on that line, so its text has no indentation of its own there. **/
	function collectElseIfMapping(statement:PhpStmt, depth:Int, container:String, containerStartByte:Int, cursor:Int, mappings:Array<PhpRenderedMapping>,
			structuralDepth:Int):Void {
		final statementText = printStatement(statement, depth).substr(tabs(depth).length);
		final statementCharOffset = container.indexOf("} else" + statementText, cursor) + "} else".length;
		if (statementCharOffset < "} else".length) {
			throw "Could not locate rendered PHP elseif for exact correlation";
		}
		final statementStartByte = containerStartByte + byteOffsetAtCharacter(container, statementCharOffset);
		final statementEndByte = statementStartByte + Bytes.ofString(statementText).length;
		final unwrapped = unwrapMappedStatement(statement);
		if (unwrapped.source != null) {
			addExactMapping(mappings, "statement", statementStartByte, statementEndByte, unwrapped.source, unwrapped.semanticNodeId, structuralDepth,
				unwrapped.traceAnchor);
		}
		collectNestedStatementMappings(unwrapped.statement, depth, statementText, statementStartByte, mappings, structuralDepth + 1);
	}

	function unwrapMappedStatement(statement:PhpStmt):{
		statement:PhpStmt,
		source:Null<reflaxe.php.ir.PhpSourceRange>,
		semanticNodeId:Null<String>,
		traceAnchor:Bool
	} {
		return switch (statement) {
			case PhpMapped(inner, source, semanticNodeId, traceAnchor):
				validateMappedStatement(inner, source, semanticNodeId);
				{
					statement: inner,
					source: source,
					semanticNodeId: semanticNodeId,
					traceAnchor: traceAnchor
				};
			case _: {
					statement: statement,
					source: null,
					semanticNodeId: null,
					traceAnchor: false
				};
		}
	}

	function validateMappedStatement(statement:PhpStmt, source:reflaxe.php.ir.PhpSourceRange, semanticNodeId:String):Void {
		if (statement == null || source == null || !source.isExact) {
			throw "Mapped PHP statement requires an exact source range";
		}
		switch (statement) {
			case PhpMapped(_, _, _, _):
				throw "Nested PHP mapping wrappers are not admitted";
			case _:
		}
		PhpStableId.validate(semanticNodeId, "statement semantic node ID");
	}

	function addExactMapping(mappings:Array<PhpRenderedMapping>, nodeKind:String, startByte:Int, endByte:Int, source:reflaxe.php.ir.PhpSourceRange,
			semanticNodeId:Null<String>, structuralDepth:Int, traceAnchor:Bool):Void {
		if (!source.isExact) {
			if (semanticNodeId != null) {
				throw "A PHP semantic node ID cannot be serialized from a legacy source range";
			}
			return;
		}
		if (semanticNodeId == null) {
			throw "An exact PHP source range requires a semantic node ID";
		}
		mappings.push(new PhpRenderedMapping(semanticNodeId, nodeKind, startByte, endByte, source, semanticNodeId, structuralDepth, traceAnchor));
	}

	function byteOffsetForLine(source:String, line:Int):Int {
		if (line <= 0) {
			throw "Generated PHP line must be one-based";
		}
		final bytes = Bytes.ofString(source);
		if (line == 1) {
			return 0;
		}
		var currentLine = 1;
		for (index in 0...bytes.length) {
			if (bytes.get(index) == 0x0a) {
				currentLine++;
				if (currentLine == line) {
					return index + 1;
				}
			}
		}
		throw "Generated PHP line is out of bounds: " + line;
	}

	function byteOffsetAtCharacter(value:String, characterOffset:Int):Int {
		if (characterOffset < 0 || characterOffset > value.length) {
			throw "Generated PHP character offset is out of bounds";
		}
		return Bytes.ofString(value.substr(0, characterOffset)).length;
	}

	function semanticStartByte(rendered:String, startByte:Int, depth:Int):Int {
		final indentation = tabs(depth);
		if (!rendered.startsWith(indentation)) {
			throw "Rendered PHP node does not have its expected indentation";
		}
		return startByte + Bytes.ofString(indentation).length;
	}

	function requireGeneratedSlice(source:String, startByte:Int, endByte:Int, expected:String, label:String):Void {
		final bytes = Bytes.ofString(source);
		if (startByte < 0
			|| endByte > bytes.length
			|| endByte <= startByte
			|| bytes.sub(startByte, endByte - startByte).toString() != expected) {
			throw "Rendered PHP byte span does not match declaration: " + label;
		}
	}

	public function printExpr(expr:PhpExpr, depth:Int = 0):String {
		return switch (expr) {
			case PhpVar(name): "$" + identifier(name);
			case PhpNull: "null";
			case PhpBool(value): value ? "true" : "false";
			case PhpInt(value): Std.string(value);
			case PhpFloat(value): floatText(value);
			case PhpString(value): quote(value);
			case PhpConst(name): qualifiedName(name, "constant");
			case PhpMagicConst(name): magicConstant(name);
			case PhpArrayRead(base, key): printDereferenced(base, depth) + "[" + printArrayKey(key, depth) + "]";
			case PhpArrayAppend(base): printDereferenced(base, depth) + "[]";
			case PhpLongArray(entries): printLongArray(entries, depth, false);
			case PhpNew(className, args): printNew(className, args, depth);
			case PhpNewDynamic(classExpr, args): printDynamicNew(classExpr, args, depth);
			case PhpStaticCall(className, method, args):
				qualifiedName(className, "class")
				+ "::"
				+ identifier(method)
				+ printCallArgs(args, depth);
			case PhpClassConst(className, constName):
				qualifiedName(className, "class") + "::" + identifier(constName);
			case PhpStaticProperty(className, property):
				qualifiedName(className, "class") + "::$" + identifier(property);
			case PhpMethodCall(target, method, args):
				printDereferenced(target, depth)
				+ "->"
				+ identifier(method)
				+ printCallArgs(args, depth);
			case PhpObjectProperty(target, property):
				printDereferenced(target, depth) + "->" + identifier(property);
			case PhpDynamicObjectProperty(target, property):
				printDynamicObjectProperty(target, property, depth);
			case PhpFunctionCall(name, args):
				qualifiedName(name, "function") + printCallArgs(args, depth);
			case PhpRequire(path, once): (once ? "require_once " : "require ") + printExpr(path, depth);
			case PhpInvoke(callable, args):
				printDereferenced(callable, depth) + printCallArgs(args, depth);
			case PhpCallableArray(target, method):
				"array( " + printExpr(target, depth) + ", " + quote(method.value) + " )";
			case PhpParenthesized(inner): "( " + printExpr(inner, depth) + " )";
			case PhpCommented(text, inner): printCommentedGroup(text, inner, depth);
			case PhpBinop(op, left, right):
				printBinaryOperand(op, left, false, depth)
				+ " "
				+ binaryOperator(op)
				+ " "
				+ printBinaryOperand(op, right, true, depth);
			case PhpInstanceOf(value, className):
				printOperand(value, bindingPower(expr), depth) + " instanceof " + qualifiedName(className, "class");
			case PhpNullCoalesce(left, right):
				printOperand(left, NULL_COALESCE_POWER + 1, depth) + " ?? " + printOperand(right, NULL_COALESCE_POWER, depth);
			case PhpTernary(condition, ifTrue, ifFalse):
				printOperand(condition, TERNARY_POWER + 1, depth)
				+ " ? "
				+ printOperand(ifTrue, TERNARY_POWER + 1, depth)
				+ " : "
				+ printOperand(ifFalse, TERNARY_POWER + 1, depth);
			case PhpAssignExpr(target, value):
				printExpr(target, depth) + " = " + printExpr(value, depth);
			case PhpPostDecrement(target): printExpr(target, depth) + "--";
			case PhpPreIncrement(target): "++" + printExpr(target, depth);
			case PhpStaticClosure(parameters, body): printStaticClosure(parameters, body, depth);
			case PhpClosure(parameters, captures, body, isStatic, returnType):
				printClosure(parameters, captures, body, isStatic, returnType, depth);
			case PhpReference(inner): "&" + printExpr(inner, depth);
			case PhpNot(inner): "! " + printOperand(inner, NOT_POWER, depth);
			case PhpNegate(inner): "- " + printOperand(inner, PREFIX_POWER, depth);
			case PhpBitNot(inner): "~ " + printOperand(inner, PREFIX_POWER, depth);
			case PhpCastArray(inner): "(array) " + printOperand(inner, PREFIX_POWER, depth);
			case PhpCastBool(inner): "(bool) " + printOperand(inner, PREFIX_POWER, depth);
			case PhpCastInt(inner): "(int) " + printOperand(inner, PREFIX_POWER, depth);
			case PhpCastString(inner): "(string) " + printOperand(inner, PREFIX_POWER, depth);
		}
	}

	/*
		Operator precedence.

		The IR is a tree, so the source language's precedence is already
		resolved into its shape. The printer's job is to write that tree so PHP
		reads it back unchanged. PHP precedence differs from Haxe: `!` binds
		tighter than comparisons, and `%` shares a level with `*` and `/`. A
		child is parenthesized when PHP would otherwise bind it differently.
		Numbers follow the PHP manual's precedence table; higher binds tighter.
	 */
	static inline final ATOM_POWER = 100;
	static inline final PREFIX_POWER = 85; // (int)-style conversions, unary minus, ++ and --
	static inline final INSTANCEOF_POWER = 80;
	static inline final NOT_POWER = 75;
	static inline final NULL_COALESCE_POWER = 15;
	static inline final TERNARY_POWER = 10;
	static inline final ASSIGNMENT_POWER = 5;
	static inline final REQUIRE_POWER = 3;

	static function binaryPower(op:String):Int {
		return switch (op) {
			case "*", "/", "%": 70;
			case "+", "-": 65;
			case "<<", ">>": 60;
			case ".": 55;
			case "<", "<=", ">", ">=": 50;
			case "==", "!=", "===", "!==", "<=>": 45;
			case "&": 40;
			case "^": 35;
			case "|": 30;
			case "&&": 25;
			case "||": 20;
			case _: throw "Unsupported PHP binary operator: " + op;
		}
	}

	static function bindingPower(expr:PhpExpr):Int {
		return switch (expr) {
			case PhpBinop(op, _, _): binaryPower(op);
			case PhpNegate(_), PhpBitNot(_), PhpCastArray(_), PhpCastBool(_), PhpCastInt(_), PhpCastString(_), PhpPostDecrement(_),
				PhpPreIncrement(_): PREFIX_POWER;
			case PhpInstanceOf(_, _): INSTANCEOF_POWER;
			case PhpNot(_): NOT_POWER;
			case PhpNullCoalesce(_, _): NULL_COALESCE_POWER;
			case PhpTernary(_, _, _): TERNARY_POWER;
			case PhpAssignExpr(_, _): ASSIGNMENT_POWER;
			case PhpRequire(_, _): REQUIRE_POWER;
			// A comment binds as the value it precedes.
			case PhpCommented(_, _): ATOM_POWER;
			case _: ATOM_POWER;
		}
	}

	/** Print `operand`, parenthesized when it binds more loosely than `minimumPower`. **/
	function printOperand(operand:PhpExpr, minimumPower:Int, depth:Int):String {
		final text = printExpr(operand, depth);
		return bindingPower(operand) < minimumPower ? "( " + text + " )" : text;
	}

	function printBinaryOperand(op:String, operand:PhpExpr, isRight:Bool, depth:Int):String {
		final text = printExpr(operand, depth);
		return binaryOperandNeedsParentheses(op, operand, isRight) ? "( " + text + " )" : text;
	}

	static function binaryOperandNeedsParentheses(op:String, operand:PhpExpr, isRight:Bool):Bool {
		final parentPower = binaryPower(op);
		final operandPower = bindingPower(operand);
		if (operandPower < parentPower) {
			return true;
		}
		final operandOp = switch (operand) {
			case PhpBinop(childOp, _, _): childOp;
			case _: return false;
		}
		// PHP 7.4 reads `.` at the level of `+` and `-` and above `<<` and `>>`;
		// PHP 8 reads it below all four. Parenthesize every mix so both agree.
		if (mixesConcatenationWithArithmetic(op, operandOp)) {
			return true;
		}
		if (operandPower > parentPower) {
			return false;
		}
		// Same level: binary operators are left-associative, so a right operand
		// keeps its grouping only with parentheses. Comparisons and equality do
		// not associate at all in PHP.
		return isRight || isNonAssociative(op);
	}

	static function mixesConcatenationWithArithmetic(parentOp:String, operandOp:String):Bool {
		final concatenationIsInvolved = parentOp == "." || operandOp == ".";
		final otherOp = parentOp == "." ? operandOp : parentOp;
		return concatenationIsInvolved
			&& parentOp != operandOp
			&& (otherOp == "+" || otherOp == "-" || otherOp == "<<" || otherOp == ">>");
	}

	static function isNonAssociative(op:String):Bool {
		return switch (op) {
			case "<", "<=", ">", ">=", "==", "!=", "===", "!==", "<=>": true;
			case _: false;
		}
	}

	/** Print the base of `->`, `[...]`, or a call, parenthesized unless PHP can dereference it directly. **/
	function printDereferenced(base:PhpExpr, depth:Int):String {
		final text = printExpr(base, depth);
		return switch (base) {
			case PhpVar(_), PhpArrayRead(_, _), PhpMethodCall(_, _, _), PhpObjectProperty(_, _), PhpDynamicObjectProperty(_, _), PhpStaticCall(_, _, _),
				PhpStaticProperty(_, _), PhpFunctionCall(_, _), PhpInvoke(_, _), PhpParenthesized(_), PhpClassConst(_, _), PhpConst(_), PhpString(_),
				PhpLongArray(_), PhpCallableArray(_, _):
				text;
			case _: "( " + text + " )";
		}
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	function printFunction(declaration:PhpFunction):String {
		return "function "
			+ (declaration.returnsByReference ? "&" : "")
			+ declaration.name.value
			+ "("
			+ declaration.parameters.map(parameter -> printParameter(parameter, 0)).join(", ")
			+ ")"
			+ printReturnType(declaration.returnType)
			+ " {\n"
			+ printStatements(declaration.body, 1)
			+ "\n}";
	}

	function printClass(declaration:PhpClass):String {
		var header = switch (declaration.kind) {
			case PhpClassKindClass: "class ";
			case PhpClassKindInterface: "interface ";
			case PhpClassKindTrait: "trait ";
		}
		header += declaration.name.value;
		switch (declaration.kind) {
			case PhpClassKindClass:
				if (declaration.extendsName != null) {
					header += " extends " + declaration.extendsName.toString();
				}
				if (declaration.implementsNames.length > 0) {
					header += " implements " + declaration.implementsNames.map(name -> name.toString()).join(", ");
				}
			case PhpClassKindInterface:
				final parents = declaration.implementsNames.copy();
				if (declaration.extendsName != null) {
					parents.unshift(declaration.extendsName);
				}
				if (parents.length > 0) {
					header += " extends " + parents.map(name -> name.toString()).join(", ");
				}
			case PhpClassKindTrait:
		}

		final members = [];
		for (property in declaration.properties) {
			members.push(printProperty(property, 1));
		}
		for (method in declaration.methods) {
			members.push(printMethod(method, 1));
		}
		return header + " {\n" + members.join("\n\n") + "\n}";
	}

	function printProperty(property:PhpProperty, depth:Int):String {
		return tabs(depth)
			+ printVisibility(property.visibility)
			+ (property.isStatic ? " static" : "")
			+ (property.propertyType == null ? "" : " " + printType(property.propertyType))
			+ " $"
			+ property.name.value
			+ (property.defaultValue == null ? "" : " = " + printExpr(property.defaultValue, depth))
			+ ";";
	}

	function printMethod(method:PhpMethod, depth:Int):String {
		final prefix = tabs(depth);
		final documentation = method.documentation == null ? "" : printMethodDoc(method.documentation, depth) + "\n";
		final signature = documentation
			+ prefix
			+ printVisibility(method.visibility)
			+ (method.isStatic ? " static" : "")
			+ " function "
			+ (method.returnsByReference ? "&" : "")
			+ method.name.value
			+ "("
			+ method.parameters.map(parameter -> printParameter(parameter, depth)).join(", ")
			+ ")"
			+ printReturnType(method.returnType);
		final methodBody = method.body;
		if (methodBody == null) {
			return signature + ";";
		}
		return signature + " {\n" + (methodBody.length == 0 ? "" : printStatements(methodBody, depth + 1) + "\n") + prefix + "}";
	}

	function printMethodDoc(documentation:PhpMethodDoc, depth:Int):String {
		final prefix = tabs(depth);
		final lines = [prefix + "/**", prefix + " * " + documentation.summary];
		if (documentation.parameters.length > 0 || documentation.returnType != null) {
			lines.push(prefix + " *");
		}
		for (parameter in documentation.parameters) {
			lines.push(printDocParameter(parameter, prefix));
		}
		if (documentation.returnType != null && documentation.returnDescription != null) {
			lines.push(prefix + " * @return " + documentation.returnType.render() + " " + documentation.returnDescription);
		}
		lines.push(prefix + " */");
		return lines.join("\n");
	}

	function printDocParameter(parameter:PhpDocParameter, prefix:String):String {
		return prefix + " * @param " + parameter.type.render() + " $" + parameter.name.value + " " + parameter.description;
	}

	function printParameter(parameter:PhpParameter, depth:Int):String {
		if (parameter == null) {
			throw "PHP parameter cannot be null";
		}
		return (parameter.type == null ? "" : printType(parameter.type) + " ")
			+ (parameter.byReference ? "&" : "")
			+ (parameter.variadic ? "..." : "")
			+ "$"
			+ parameter.name.value
			+ (parameter.defaultValue == null ? "" : " = " + printExpr(parameter.defaultValue, depth));
	}

	function printReturnType(type:Null<PhpType>):String {
		return type == null ? "" : ": " + printType(type);
	}

	function printType(type:PhpType):String {
		return switch (type) {
			case PhpNamedType(name): name.toString();
			case PhpArrayType: "array";
			case PhpBoolType: "bool";
			case PhpCallableType: "callable";
			case PhpFloatType: "float";
			case PhpIntType: "int";
			case PhpIterableType: "iterable";
			case PhpObjectType: "object";
			case PhpStringType: "string";
			case PhpVoidType: "void";
			case PhpNullableType(inner):
				switch (inner) {
					case PhpVoidType | PhpNullableType(_): throw "Invalid nullable PHP type";
					case _: "?" + printType(inner);
				}
		}
	}

	function printVisibility(value:PhpVisibility):String {
		return switch (value) {
			case PhpPublic: "public";
			case PhpProtected: "protected";
			case PhpPrivate: "private";
		}
	}

	function stableDeclarationName(file:PhpFile, declaration:PhpDeclaration):String {
		final prefix = file.namespace == null ? "" : file.namespace.toString() + "\\";
		return switch (declaration) {
			case PhpFunctionDeclaration(value): "function:" + prefix + value.name.value;
			case PhpClassDeclaration(value):
				switch (value.kind) {
					case PhpClassKindClass: "class:" + prefix + value.name.value;
					case PhpClassKindInterface: "interface:" + prefix + value.name.value;
					case PhpClassKindTrait: "trait:" + prefix + value.name.value;
				}
		}
	}

	function declarationSymbolIdentity(file:PhpFile, declaration:PhpDeclaration):String {
		final namespace = file.namespace == null ? "" : file.namespace.toString() + "\\";
		return switch (declaration) {
			case PhpFunctionDeclaration(value): "function:" + (namespace + value.name.value).toLowerCase();
			case PhpClassDeclaration(value): "class-like:" + (namespace + value.name.value).toLowerCase();
		}
	}

	function declarationSource(declaration:PhpDeclaration) {
		return switch (declaration) {
			case PhpFunctionDeclaration(value): value.source;
			case PhpClassDeclaration(value): value.source;
		}
	}

	function printStaticClosure(parameters:Array<String>, body:Array<PhpStmt>, depth:Int):String {
		return "static function ("
			+ parameters.map(parameter -> "$" + identifier(parameter)).join(", ")
			+ ") {\n"
			+ printStatements(body, depth + 1)
			+ "\n"
			+ tabs(depth)
			+ "}";
	}

	function printClosure(parameters:Array<PhpParameter>, captures:Array<PhpClosureCapture>, body:Array<PhpStmt>, isStatic:Bool, returnType:Null<PhpType>,
			depth:Int):String {
		if (parameters == null || captures == null || body == null) {
			throw "PHP closure fields cannot be null";
		}
		final validatedParameters = PhpParameter.validatedCopy(parameters);
		final captureNames:Map<String, Bool> = [];
		for (capture in captures) {
			if (capture == null) {
				throw "PHP closure captures cannot contain null";
			}
			if (captureNames.exists(capture.name.value)) {
				throw "Duplicate PHP closure capture: " + capture.name.value;
			}
			captureNames.set(capture.name.value, true);
		}
		final useClause = captures.length == 0 ? "" : " use ("
			+ captures.map(capture -> (capture.byReference ? "&" : "") + "$" + capture.name.value).join(", ")
			+ ")";
		return (isStatic ? "static " : "")
			+ "function ("
			+ validatedParameters.map(parameter -> printParameter(parameter, depth)).join(", ")
			+ ")"
			+ useClause
			+ printReturnType(returnType)
			+ " {\n"
			+ printStatements(body, depth + 1)
			+ "\n"
			+ tabs(depth)
			+ "}";
	}

	function printDynamicObjectProperty(target:PhpExpr, property:PhpExpr, depth:Int):String {
		final renderedTarget = printDereferenced(target, depth);
		return switch (property) {
			case PhpVar(name): renderedTarget + "->$" + identifier(name);
			case _: renderedTarget + "->{" + printExpr(property, depth) + "}";
		}
	}

	function printArrayKey(key:PhpExpr, depth:Int):String {
		return switch (key) {
			case PhpString(_) | PhpInt(_): printExpr(key, depth);
			case _: " " + printExpr(key, depth) + " ";
		}
	}

	function printLongArray(entries:Array<PhpArrayEntry>, depth:Int, indentFirstLine:Bool):String {
		if (entries.length == 0) {
			return "array()";
		}

		final renderedKeys = entries.map(entry -> entry.key == null ? null : printExpr(entry.key, depth + 1));
		final longestAligned = LAST_ALIGNED_COLUMN - 2 - (depth + 1) * 4;
		var keyWidth = 0;
		for (key in renderedKeys) {
			if (key != null && key.length > keyWidth && key.length <= longestAligned) {
				keyWidth = key.length;
			}
		}

		final lines = [(indentFirstLine ? tabs(depth) : "") + "array("];
		for (index in 0...entries.length) {
			final entry = entries[index];
			final key = renderedKeys[index];
			final value = printExpr(entry.value, depth + 1);
			if (key == null) {
				lines.push(tabs(depth + 1) + value + ",");
			} else {
				lines.push(tabs(depth + 1) + key + StringTools.rpad(" ", " ", keyWidth - key.length + 1) + "=> " + value + ",");
			}
		}
		lines.push(tabs(depth) + ")");
		return lines.join("\n");
	}

	function printNew(className:String, args:Array<PhpExpr>, depth:Int):String {
		final renderedClass = qualifiedName(className, "class");
		if (args.length == 0) {
			return "new " + renderedClass + "()";
		}
		if (args.length == 1 && exprIsMultiline(args[0])) {
			return "new " + renderedClass + "(\n" + printMultilineArg(args[0], depth + 1) + "\n" + tabs(depth) + ")";
		}
		return "new " + renderedClass + "( " + args.map(arg -> printExpr(arg, depth)).join(", ") + " )";
	}

	function printDynamicNew(classExpr:PhpExpr, args:Array<PhpExpr>, depth:Int):String {
		final className = printExpr(classExpr, depth);
		return args.length == 0 ? "new " + className + "()" : "new "
			+ className
			+ "( "
			+ args.map(arg -> printExpr(arg, depth)).join(", ")
			+ " )";
	}

	function printMultilineArg(expr:PhpExpr, depth:Int):String {
		return switch (expr) {
			case PhpLongArray(entries): printLongArray(entries, depth, true);
			case _: printExpr(expr, depth);
		}
	}

	function printCallArgs(args:Array<PhpExpr>, depth:Int):String {
		if (args.length == 0) {
			return "()";
		}
		if (!Lambda.exists(args, hasCommented)) {
			return "( " + args.map(arg -> printExpr(arg, depth)).join(", ") + " )";
		}
		// One argument on each line, so a commented argument stands on its own line after its comment.
		final inner = depth + 1;
		return "(\n" + [for (arg in args) tabs(inner) + printArgumentLine(arg, inner)].join(",\n") + "\n" + tabs(depth) + ")";
	}

	function printArgumentLine(arg:PhpExpr, depth:Int):String {
		return switch (arg) {
			case PhpCommented(text, value): "/* " + comment(text) + " */\n" + tabs(depth) + printExpr(value, depth);
			case _: printExpr(arg, depth);
		}
	}

	/**
		A commented value outside an argument list: in parentheses, with the
		comment on its own line and the value on the next. Gettext extractors
		such as `wp i18n make-pot` give a comment to every call on its own line
		and the next, so nothing else may share either line: an uncommented
		call is then at least two lines after the comment.
	**/
	function printCommentedGroup(text:String, value:PhpExpr, depth:Int):String {
		final inner = depth + 1;
		return "(\n" + tabs(inner) + "/* " + comment(text) + " */\n" + tabs(inner) + printExpr(value, inner) + "\n" + tabs(depth) + ")";
	}

	/** Whether an expression holds a commented value outside a closure body, whose statements stand on their own lines. */
	function hasCommented(expr:PhpExpr):Bool {
		return switch (expr) {
			case PhpCommented(_, _): true;
			case PhpVar(_) | PhpNull | PhpBool(_) | PhpInt(_) | PhpFloat(_) | PhpString(_) | PhpConst(_) | PhpMagicConst(_) | PhpClassConst(_, _) |
				PhpStaticProperty(_, _) | PhpLongArray(_) | PhpStaticClosure(_, _) | PhpClosure(_, _, _, _, _):
				false;
			case PhpArrayRead(base, key): hasCommented(base) || hasCommented(key);
			case PhpArrayAppend(base): hasCommented(base);
			case PhpNew(_, args) | PhpStaticCall(_, _, args) | PhpFunctionCall(_, args): Lambda.exists(args, hasCommented);
			case PhpNewDynamic(target, args) | PhpMethodCall(target, _, args) | PhpInvoke(target, args): hasCommented(target) || Lambda.exists(args,
					hasCommented);
			case PhpObjectProperty(target, _) | PhpCallableArray(target, _): hasCommented(target);
			case PhpDynamicObjectProperty(target, property): hasCommented(target) || hasCommented(property);
			case PhpRequire(inner, _) | PhpParenthesized(inner) | PhpInstanceOf(inner, _) | PhpPostDecrement(inner) | PhpPreIncrement(inner) |
				PhpReference(inner) | PhpNot(inner) | PhpNegate(inner) | PhpBitNot(inner) | PhpCastArray(inner) | PhpCastBool(inner) | PhpCastInt(inner) |
				PhpCastString(inner):
				hasCommented(inner);
			case PhpBinop(_, left, right) | PhpNullCoalesce(left, right) | PhpAssignExpr(left, right): hasCommented(left) || hasCommented(right);
			case PhpTernary(condition, ifTrue, ifFalse): hasCommented(condition) || hasCommented(ifTrue) || hasCommented(ifFalse);
		}
	}

	function exprIsMultiline(expr:PhpExpr):Bool {
		return switch (expr) {
			case PhpLongArray(_): true;
			case _: false;
		}
	}

	function binaryOperator(value:String):String {
		return switch (value) {
			case "+", "-", "*", "/", "%", ".", "==", "===", "!=", "!==", ">", ">=", "<", "<=", "<=>", "&&", "||", "&", "|", "^", "<<", ">>":
				value;
			case _:
				throw "Unsupported PHP binary operator: " + value;
		}
	}

	function magicConstant(value:String):String {
		return switch (value) {
			case "__CLASS__", "__DIR__", "__FILE__", "__FUNCTION__", "__LINE__", "__METHOD__", "__NAMESPACE__", "__TRAIT__":
				value;
			case _:
				throw "Unsupported PHP magic constant: " + value;
		}
	}

	function qualifiedName(value:String, label:String):String {
		var body = value;
		if (body.startsWith("\\")) {
			body = body.substr(1);
		}
		if (body.length == 0) {
			throw "Empty PHP " + label;
		}
		for (part in body.split("\\")) {
			identifier(part);
		}
		return value;
	}

	function identifier(value:String):String {
		final normalized = value == "new" ? "__construct" : value;
		if (!IDENTIFIER.match(normalized)) {
			throw "Invalid PHP identifier: " + value;
		}
		return normalized;
	}

	/** A Float literal, which PHP tells from an Int by its point. **/
	static function floatText(value:Float):String {
		if (!Math.isFinite(value)) {
			throw "PHP has no literal for this number: " + value;
		}
		final text = Std.string(value);
		return ~/[.eE]/.match(text) ? text : text + ".0";
	}

	function quote(value:String):String {
		if (value.indexOf("\r") != -1 || value.indexOf("\n") != -1 || value.indexOf("\t") != -1) {
			return "\""
				+ value.split("\\")
					.join("\\\\")
					.split("$")
					.join("\\$")
					.split("\"")
					.join("\\\"")
					.split("\r")
					.join("\\r")
					.split("\n")
					.join("\\n")
					.split("\t")
					.join("\\t")
					.split("\x0b")
					.join("\\v")
					.split("\x0c")
					.join("\\f") + "\"";
		}
		return "'" + value.split("\\").join("\\\\").split("'").join("\\'") + "'";
	}

	function comment(value:String):String {
		if (value == null || value.length == 0 || value.indexOf("\x00") != -1 || value.indexOf("\r") != -1 || value.indexOf("\n") != -1
			|| value.indexOf("*/") != -1) {
			throw "PHP block comment must be one safe non-empty line";
		}
		return value;
	}

	function tabs(count:Int):String {
		final out = new StringBuf();
		for (_ in 0...count) {
			out.add("\t");
		}
		return out.toString();
	}
}
