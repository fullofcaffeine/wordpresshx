package wordpresshx;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import wordpresshx._internal.PluginErrors;
#end

/**
	The program that `wphx test` compiles and runs on the Haxe interpreter.

	`wphx test` names the test classes, every `*Test.hx` module of the project's
	test roots, in the `wordpress-hx-test-classes` define. Each public static
	function without parameters of those classes is one test, called in
	declaration order. A test passes when it returns and fails when it throws.

	The last line it prints is always `<n> passed, <m> failed`. It exits with 0
	when every test passes, with `FAILED_EXIT` when a test fails or there is no
	test, and with another status only when the interpreter itself stops, for
	example on a compile error. `wphx test` accepts a run only when the status
	and that last line agree, so a test that ends the process early fails.
**/
class TestRunner {
	static inline final FAILED_EXIT = 3;

	static var failures = 0;

	static function main():Void {
		final total = runAll();
		if (total == 0) {
			Sys.println("no tests: a test is a public static function without parameters in a *Test class");
		}
		Sys.println(Std.string(total - failures) + " passed, " + Std.string(failures) + " failed");
		Sys.exit(total > 0 && failures == 0 ? 0 : FAILED_EXIT);
	}

	static function check(name:String, test:() -> Void):Void {
		try {
			test();
			Sys.println("✓ " + name);
		} catch (error:haxe.Exception) {
			failures++;
			Sys.println("✗ " + name + ": " + error.message);
		}
	}

	/** One `check` call per test, then the number of tests. */
	static macro function runAll():ExprOf<Int> {
		final listed = Context.definedValue("wordpress-hx-test-classes");
		if (listed == null || listed.length == 0) {
			PluginErrors.NoTestClasses.fatal("The test program was compiled without wordpress-hx-test-classes, the test classes that wphx test names",
				Context.currentPos());
		}
		final calls:Array<Expr> = [];
		for (className in listed.split(",")) {
			final statics = switch Context.getType(className) {
				case TInst(reference, _): reference.get().statics.get();
				case _: PluginErrors.TestTypeNotClass.fatal("wphx test runs " + className + ", which is not a class", Context.currentPos());
			};
			for (field in statics) {
				if (!field.isPublic) {
					continue;
				}
				switch [field.kind, Context.follow(field.type)] {
					case [FMethod(MethMacro), _]:
					case [FMethod(_), TFun([], _)]:
						final path = className.split(".").concat([field.name]);
						calls.push(macro check($v{path.join(".")}, () -> $p{path}()));
					case _:
				}
			}
		}
		final total = calls.length;
		calls.push(macro $v{total});
		return macro $b{calls};
	}
}
