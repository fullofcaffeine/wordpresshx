package wordpresshx;

#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.PositionTools;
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
		// The failure is where the test reached an extern, also when the code caught the error and went on.
		if (test == running && ReachedExtern.message == null) {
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
		final early = ReachedExtern.message;
		if (early != null) {
			// Also when the code caught the error: its tests could pass with a value that no extern gave.
			final text = "the initial value of a static field reached an extern before the first test; read it in a function instead: " + early + "\n";
			#if js
			NodeProcess.stderr.write(text, () -> NodeProcess.exit(1));
			return;
			#else
			Sys.stderr().writeString(text);
			Sys.exit(1);
			#end
		}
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
		ReachedExtern.message = null;
		var thrown:Null<String> = null;
		try {
			test();
		} catch (error:haxe.Exception) {
			#if php
			caught(error);
			#end
			thrown = error.message;
		}
		final message = ReachedExtern.message ?? thrown;
		if (message == null) {
			results.add(name + "\n");
			print("✓ " + name);
			return;
		}
		failures++;
		results.add(name + "\t" + file + "\t" + Std.string(line) + "\n " + message.split("\n").join("\n ") + "\n");
		print("✗ " + name + " (" + file + ":" + Std.string(line) + "): " + message);
	}

	#if php
	/** `TestExterns` calls it first in each `catch` of the project: an error of PHP about a missing extern fails the test. */
	@:noCompletion public static function caught<T>(thrown:T):Void {
		if (!Std.isOfType(thrown, php.Throwable)) {
			return;
		}
		final error:String = php.Syntax.code("{0}->getMessage()", thrown);
		for (line in (haxe.Resource.getString("wordpress-hx-test-externs") ?? "").split("\n")) {
			final fields = line.split("\t");
			if (fields[0] == error) {
				ReachedExtern.by(fields[1]);
			}
		}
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
