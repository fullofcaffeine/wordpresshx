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
/** Node's `process`, for the exit status; Haxe has no `Sys` in JavaScript. */
@:native("process")
private extern class NodeProcess {
	static function exit(status:Int):Void;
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

	The last line it prints is always `<n> passed, <m> failed`. It exits with 0
	when every test passes, with `FAILED_EXIT` when a test fails or there is no
	test, and with another status only when the target itself stops, for
	example on a compile error. `wphx test` accepts a run only when the status
	and that last line agree, so a test that ends the process early fails.
**/
class TestRunner {
	static inline final FAILED_EXIT = 3;

	/**
		The line of the test's statement that runs now, which `markStatements`
		sets before each one. A target's own stack trace would name a
		generated file, or the helper that threw and not the failed check.
	**/
	@:noCompletion public static var line = 0;

	static var failures = 0;

	static function main():Void {
		final total = runAll();
		if (total == 0) {
			print("no tests: a test is a public static function without parameters in a *Test class");
		}
		print(Std.string(total - failures) + " passed, " + Std.string(failures) + " failed");
		exit(total > 0 && failures == 0 ? 0 : FAILED_EXIT);
	}

	static function check(name:String, file:String, test:() -> Void):Void {
		try {
			test();
			print("✓ " + name);
		} catch (error:haxe.Exception) {
			failures++;
			print("✗ " + name + " (" + file + ":" + Std.string(line) + "): " + error.message);
		}
	}

	static function print(text:String):Void {
		#if js
		js.html.Console.log(text);
		#else
		Sys.println(text);
		#end
	}

	static function exit(status:Int):Void {
		#if js
		NodeProcess.exit(status);
		#else
		Sys.exit(status);
		#end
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
	/** Set `line` before each statement of the functions that can be tests; what they call stays as written. */
	static function markStatements():Array<Field> {
		final fields = Context.getBuildFields();
		for (field in fields) {
			final access = field.access ?? [];
			switch field.kind {
				case FFun(method) if (method.args.length == 0 && access.contains(APublic) && access.contains(AStatic) && !access.contains(AMacro)):
					final body = method.expr;
					if (body != null) {
						// `function test() check();` has a body without a block.
						method.expr = marked(body.expr.match(EBlock(_)) ? body : {expr: EBlock([body]), pos: body.pos});
					}
				case _:
			}
		}
		return fields;
	}

	static function marked(expression:Expr):Expr {
		final inner = ExprTools.map(expression, marked);
		return switch inner.expr {
			case EBlock(statements):
				final all:Array<Expr> = [];
				for (statement in statements) {
					final position = statement.pos;
					all.push(macro @:pos(position) wordpresshx.TestRunner.line = $v{lineOf(position)});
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
