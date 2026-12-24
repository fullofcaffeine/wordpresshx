package wordpresshx;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.PositionTools;
import haxe.macro.Type.ClassType;
import wordpresshx._internal.PluginErrors;
#end

#if js
/** What the runner needs of Node, which Haxe's JavaScript does not know. */
@:native("process")
private extern class NodeProcess {
	static final stdout:NodeStream;
	static final stderr:NodeStream;
	static function on<T>(event:String, handle:(reason:T) -> Void):Void;
	static function exit(status:Int):Void;
}

private extern class NodeStream {
	/** `written` runs when this text, and all text before it, has left the process. */
	function write(text:String, written:() -> Void):Bool;
}

@:jsRequire("fs")
private extern class NodeFiles {
	static function writeFileSync(path:String, text:String):Void;
}

@:native("globalThis")
private extern class NodeGlobal {
	static function setImmediate(run:() -> Void):Void;
}
#end

/**
	The program that `wphx test` compiles and runs: on the Haxe interpreter,
	and with `--targets` also as PHP and as JavaScript in Node.

	`wphx test` names the test classes, every `*Test.hx` module of the project's
	test roots, in the `wordpress-hx-test-classes` define. Each public static
	function without parameters of those classes is one test, called in
	declaration order. A test passes when it returns and fails when it throws.
	The line of a failed test, `✗ <test> (<file>:<line>): <message>`, names the
	statement of the test that was running.

	The last line it prints is always `<n> passed, <m> failed`. What it prints
	is for people, since a test can print anything too. `wphx test` reads the
	results from the file of the `wordpress-hx-test-results` define, which the
	runner writes after the last test, so a test that ends the process early
	leaves none. It exits with 0 when every test passes, with `FAILED_EXIT` when
	a test fails or there is no test, and with another status only when the
	target itself stops, for example on a compile error.

	In the file, a line `<test>` is a passed test and a line
	`<test>	<file>	<line>`, with tabs, a failed one. The lines of its message
	follow, each after a space.
**/
class TestRunner {
	static inline final FAILED_EXIT = 3;

	/**
		`markStatements` calls it before each statement of a test, to keep the
		line that runs. A target's own stack trace would name a generated file,
		or the helper that threw and not the failed check. For the same reason,
		a test that another test calls does not count.
	**/
	@:noCompletion public static function at(test:String, statement:Int):Void {
		if (test == running) {
			line = statement;
		}
	}

	static var running = "";
	static var line = 0;
	static final results = new StringBuf();

	#if js
	/** Why a promise that nothing handles was rejected, or null when there was none. */
	static var rejection:Null<String> = null;

	static function reject<T>(reason:T):Void {
		rejection = Std.string(reason);
	}
	#end

	static var failures = 0;

	static function main():Void {
		#if js
		NodeProcess.on("unhandledRejection", reject);
		#end
		final total = runAll();
		if (total == 0) {
			print("no tests: a test is a public static function without parameters in a *Test class");
		}
		final summary = Std.string(total - failures) + " passed, " + Std.string(failures) + " failed";
		final status = total > 0 && failures == 0 ? 0 : FAILED_EXIT;
		#if js
		// Node tells of a rejected promise that nothing handles before it calls setImmediate. A test may have left a
		// timer, so the runner exits, but only when all output is written: Node may write to a pipe later.
		NodeGlobal.setImmediate(() -> {
			final reason = rejection;
			if (reason != null) {
				NodeProcess.stdout.write("",
					() -> NodeProcess.stderr.write("a promise was rejected, and nothing handled it: " + reason + "\n", () -> NodeProcess.exit(1)));
				return;
			}
			NodeFiles.writeFileSync(resultsPath(), results.toString());
			NodeProcess.stdout.write(summary + "\n", () -> NodeProcess.exit(status));
		});
		#else
		sys.io.File.saveContent(resultsPath(), results.toString());
		print(summary);
		Sys.exit(status);
		#end
	}

	static function check(name:String, file:String, test:() -> Void):Void {
		running = name;
		try {
			test();
			results.add(name + "\n");
			print("✓ " + name);
		} catch (error:haxe.Exception) {
			var message = error.message;
			#if php
			message = missingExtern(message) ?? message;
			#end
			failures++;
			results.add(name + "\t" + file + "\t" + Std.string(line) + "\n " + message.split("\n").join("\n ") + "\n");
			print("✗ " + name + " (" + file + ":" + Std.string(line) + "): " + message);
		}
	}

	#if php
	/** What to say instead of PHP's own error about a function, constant or class of an extern, or null for another error. */
	static function missingExtern(error:String):Null<String> {
		for (line in (haxe.Resource.getString("wordpress-hx-test-externs") ?? "").split("\n")) {
			final fields = line.split("\t");
			if (fields[0] == error) {
				return fields[1];
			}
		}
		return null;
	}
	#end

	static function print(text:String):Void {
		#if js
		js.html.Console.log(text);
		#else
		Sys.println(text);
		#end
	}

	static macro function resultsPath():ExprOf<String> {
		return macro $v{Context.definedValue("wordpress-hx-test-results")};
	}

	/** One `check` call per test, then the number of tests. */
	static macro function runAll():ExprOf<Int> {
		final listed = Context.definedValue("wordpress-hx-test-classes");
		if (listed == null || listed.length == 0) {
			PluginErrors.NotBuiltByWphx.fatal("Haxe was started without `wordpress-hx-test-classes`, the test classes that `wphx test` passes",
				Context.currentPos());
		}
		final classes = listed.split(",");
		// Before the first class is typed, because one test class may use another.
		for (className in classes) {
			Compiler.addGlobalMetadata(className, "@:build(wordpresshx.TestRunner.markStatements())", false);
		}
		final calls:Array<Expr> = [];
		for (className in classes) {
			final statics = switch Context.getType(className) {
				case TInst(reference, _): reference.get().statics.get();
				case _: PluginErrors.TestTypeNotClass.fatal("`" + className + "` is not a class", className, Context.currentPos());
			};
			for (field in statics) {
				if (!field.isPublic) {
					continue;
				}
				switch [field.kind, Context.follow(field.type)] {
					case [FMethod(MethMacro), _]:
					case [FMethod(_), TFun([], _)]:
						final path = className.split(".").concat([field.name]);
						final file = Context.getPosInfos(field.pos).file.split("\\").join("/");
						calls.push(macro check($v{path.join(".")}, $v{file}, () -> $p{path}()));
					case _:
				}
			}
		}
		final total = calls.length;
		calls.push(macro $v{total});
		return macro $b{calls};
	}

	#if macro
	/** Call `at` before each statement of the functions that can be tests; what they call stays as written. */
	static function markStatements():Array<Field> {
		final fields = Context.getBuildFields();
		final type = Context.getLocalClass()?.toString();
		for (field in fields) {
			final access = field.access ?? [];
			switch field.kind {
				case FFun(method) if (method.args.length == 0 && access.contains(APublic) && access.contains(AStatic) && !access.contains(AMacro)):
					final body = method.expr;
					if (body != null) {
						// `function test() check();` has a body without a block.
						method.expr = marked(body.expr.match(EBlock(_)) ? body : {expr: EBlock([body]), pos: body.pos}, type + "." + field.name);
					}
				case _:
			}
		}
		return fields;
	}

	static function marked(expression:Expr, test:String):Expr {
		final inner = ExprTools.map(expression, part -> marked(part, test));
		return switch inner.expr {
			case EBlock(statements):
				final all:Array<Expr> = [];
				for (statement in statements) {
					final position = statement.pos;
					all.push(macro @:pos(position) wordpresshx.TestRunner.at($v{test}, $v{lineOf(position)}));
					all.push(statement);
				}
				{expr: EBlock(all), pos: inner.pos};
			case _: inner;
		};
	}

	static function lineOf(position:Position):Int {
		return PositionTools.toLocation(position).range.start.line;
	}
	#end
}

#if macro
/**
	Externs in the compile of `wphx test`. An extern declares code that only
	WordPress or PHP has. A test that reaches one fails, with a message that
	names it; the other tests run.

	PHP finds out when the call runs, so there only the message changes. The
	interpreter looks up every function that the compiled code names before
	the first test starts, and JavaScript the parent of every class.
	There, each extern is bound to a stand-in, a class made here whose
	functions throw. The extern keeps its own declaration, so Haxe checks each
	use of it as in a build.
**/
class TestExterns {
	static inline final PACKAGE = "wordpresshx_test_externs";

	/** The errors of PHP about the project's externs that it does not have, one line each: the error, a tab, the message. */
	static inline final PHP_ERRORS = "wordpress-hx-test-externs";

	static var standIns = 0;

	public static function prepare():Void {
		if (Context.defined("php")) {
			Context.onAfterTyping(types -> {
				final lines:Array<String> = [];
				for (type in types) {
					switch type {
						case TClassDecl(_.get() => declared) if (declared.isExtern && place(declared.pos) != null):
							for (line in phpErrors(declared)) {
								lines.push(line);
							}
						case _:
					}
				}
				Context.addResource(PHP_ERRORS, haxe.io.Bytes.ofString(lines.join("\n")));
			});
		} else {
			Compiler.allowPackage("php");
			Compiler.addGlobalMetadata("", "@:build(wordpresshx.TestRunner.TestExterns.bind())", true, true, false);
		}
	}

	static function phpErrors(type:ClassType):Array<String> {
		final path = pathOf(type);
		if (!type.meta.has(":phpGlobal")) {
			final name = (nativeName(type.meta.get()) ?? type.pack.concat([type.name]).join(".")).split(".").join("\\");
			return [
				for (kind in ["Class", "Interface"])
					'$kind "$name" not found\t' + message(path, type.pos)
			];
		}
		final lines:Array<String> = [];
		for (field in type.statics.get()) {
			final name = nativeName(field.meta.get()) ?? field.name;
			final text = message(path + "." + field.name, field.pos);
			lines.push('Call to undefined function $name()\t' + text);
			// Haxe also writes a function that is used as a value as a constant.
			lines.push('Undefined constant "$name"\t' + text);
		}
		return lines;
	}

	/** The build macro of every class: it binds an extern to a stand-in, and takes out PHP's own code, which types only for PHP. */
	static function bind():Null<Array<Field>> {
		final type = Context.getLocalClass()?.get();
		if (type == null || type.isInterface) {
			return null;
		}
		final ofPhp = type.pack[0] == "php";
		if (!ofPhp && (isStandard(type.pos) || (type.isExtern && Context.defined("js") && worksInNode(type)))) {
			return null;
		}
		final path = pathOf(type);
		final global = ofPhp || type.meta.has(":phpGlobal");
		final fields:Array<Field> = [];
		final standIn:Array<Field> = [];
		var changed = false;
		for (field in Context.getBuildFields()) {
			final access = field.access ?? [];
			final isStatic = access.contains(AStatic);
			final fails = failing(global
				&& field.name != "new"
				&& field.name != "_new" ? path + "." + field.name : path, global ? field.pos : type.pos, ofPhp);
			switch field.kind {
				case FFun(method) if (type.isExtern && method.expr == null):
					standIn.push(throwing(field.name, isStatic, method.args.length, fails, field.pos));
				case FFun(method) if (access.contains(AExtern) && method.expr == null):
					// `extern static function` in a class that also has other code.
					field.access = access.filter(modifier -> modifier != AExtern);
					method.expr = failing(path + "." + field.name, field.pos, false);
					changed = true;
				case FFun(method)
					if (ofPhp
						&& !type.isExtern
						&& !access.contains(AMacro)
						&& method.expr != null
						&& field.name != "new"
						&& (method.ret != null || field.name == "__init__")):
					method.expr = field.name == "__init__" ? macro {} : fails;
				case FVar(valueType, value) if (ofPhp && isStatic && value != null && !access.contains(AInline)):
					// Runs before the first test, so it may not throw.
					field.kind = FVar(valueType, macro try $value catch (_:haxe.Exception) null);
				case FVar(valueType, null) | FProp("default", _, valueType, null) if (isStatic
					&& (type.isExtern || access.contains(AExtern))):
					// A value cannot throw, so reading it becomes a call of a getter.
					final canSet = !access.contains(AFinal) && !field.kind.match(FProp(_, "never" | "null", _, _));
					field.access = access.filter(modifier -> modifier != AFinal && modifier != AExtern);
					field.kind = FProp("get", canSet ? "set" : "never", valueType);
					for (accessor in (canSet ? ["get_", "set_"] : ["get_"])) {
						final name = accessor + field.name;
						fields.push({
							name: name,
							access: [AStatic],
							kind: FFun({
								args: accessor == "get_" ? [] : [{name: "value", type: valueType}],
								ret: valueType,
								expr: type.isExtern ? null : failing(path + "." + field.name, field.pos, false)
							}),
							pos: field.pos
						});
						standIn.push(throwing(name, true, 1, fails, field.pos));
					}
					changed = true;
				case FVar(_, null) | FProp(_, _, _, null) if (type.isExtern && !isStatic):
					// Never read, since nothing makes an object of the class.
					standIn.push({
						name: field.name,
						access: [APublic],
						kind: FVar(macro :Null<Int>),
						pos: field.pos
					});
				case _:
			}
			fields.push(field);
		}
		if (type.isExtern) {
			// For an extern whose parent declares the constructor. A second `new` is left out.
			standIn.push(throwing("new", false, inheritedArguments(type), failing(path, type.pos, ofPhp), type.pos));
			if (Context.defined("js")) {
				// Genes writes the `super(...)` of a class that extends an extern as `Parent.call(this, ...)`.
				standIn.push(throwing("call", true, 0, failing(path, type.pos, ofPhp), type.pos));
			}
			bindTo(type, standIn);
			for (field in fields) {
				// The stand-in has the Haxe names.
				field.meta = field.meta?.filter(entry -> entry.name != ":native");
			}
		}
		return type.isExtern || ofPhp || changed ? fields : null;
	}

	static function bindTo(type:ClassType, fields:Array<Field>):Void {
		final name = "Extern" + standIns++;
		Context.defineType({
			pack: [PACKAGE],
			name: name,
			meta: [{name: ":keep", pos: type.pos}],
			kind: TDClass(),
			// An overloaded function has several declarations and one name.
			fields: [
				for (index => field in fields)
					if (!Lambda.exists(fields.slice(0, index), other -> other.name == field.name)) field
			],
			pos: type.pos
		});
		type.meta.remove(":native");
		if (Context.defined("js")) {
			// `wphx test` maps `#tests/` to the compiled files.
			type.meta.add(":jsRequire", [macro $v{'#tests/$PACKAGE/$name.js'}, macro $v{name}], type.pos);
		} else {
			type.meta.add(":native", [macro $v{'$PACKAGE.$name'}], type.pos);
		}
	}

	/** How many arguments the constructor takes that a class has from its parents. */
	static function inheritedArguments(type:ClassType):Int {
		final parent = type.superClass?.t.get();
		if (parent == null) {
			return 0;
		}
		final constructor = parent.constructor?.get();
		return switch constructor == null ? null : Context.follow(constructor.type) {
			case null: inheritedArguments(parent);
			case TFun(arguments, _): arguments.length;
			case _: 0;
		};
	}

	/** A function of a stand-in. Haxe checks a call against the extern, so here any types do. */
	static function throwing(name:String, isStatic:Bool, count:Int, body:Expr, position:Position):Field {
		return {
			name: name,
			access: isStatic ? [APublic, AStatic] : [APublic],
			kind: FFun({
				params: name == "new" ? [] : [{name: "Result"}],
				args: [
					for (index in 0...count)
						{name: "argument" + index, opt: true, type: macro :Null<Int>}
				],
				ret: name == "new" ? null : macro :Result,
				expr: body
			}),
			pos: position
		};
	}

	static function failing(name:String, position:Position, ofPhp:Bool):Expr {
		final text = ofPhp ? '$name is PHP\'s own, and this target is not PHP. Test it with `--targets php`, or move what you test into a function that does not use it.' : message(name,
			position);
		return macro @:pos(position) throw new haxe.Exception($v{text});
	}

	static function message(name:String, position:Position):String {
		final at = place(position);
		final named = at == null ? name : '$name ($at)';
		return
			'$named is an extern: its code is in WordPress or PHP, not in this test run. Move what you test into a function that does not use it, and try the extern in WordPress, such as with `wphx dev`.';
	}

	/** `src/acme/Native.hx:5`, or null outside the project, whose class paths alone are relative. */
	static function place(position:Position):Null<String> {
		final file = Context.getPosInfos(position).file;
		return Path.isAbsolute(file) ? null : file.split("\\").join("/") + ":" + PositionTools.toLocation(position).range.start.line;
	}

	static function isStandard(position:Position):Bool {
		final file = Path.normalize(Context.getPosInfos(position).file);
		return Lambda.exists(Compiler.getConfiguration().stdPath, root -> StringTools.startsWith(file, Path.normalize(root)));
	}

	/** Whether the test may use this extern in Node: it is not the project's, names a JavaScript module, or a global of Node. */
	static function worksInNode(type:ClassType):Bool {
		if (place(type.pos) == null || type.meta.has(":jsRequire")) {
			return true;
		}
		final global = (nativeName(type.meta.get()) ?? type.name).split(".")[0];
		return !type.meta.has(":phpGlobal") && (Context.definedValue("wordpress-hx-test-node-globals") ?? "").split(",").contains(global);
	}

	/** The name of a class as the author writes it, `acme.Native` or `acme.Module.Native`. */
	static function pathOf(type:ClassType):String {
		final name = switch type.kind {
			case KAbstractImpl(_.get() => declared): declared.name;
			case KModuleFields(_): return type.module;
			case _: type.name;
		};
		return type.module.split(".").pop() == name ? type.module : type.module + "." + name;
	}

	static function nativeName(meta:Metadata):Null<String> {
		for (entry in meta) {
			switch entry {
				case {name: ":native", params: [{expr: EConst(CString(name))}]}:
					return name;
				case _:
			}
		}
		return null;
	}
}
#end
