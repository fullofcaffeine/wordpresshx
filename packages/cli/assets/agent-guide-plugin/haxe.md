# Haxe for PHP and TypeScript developers, and tests

- **Null.** Only `Null<T>` and `?field` can be null, and the compiler refuses to use one untested. Test a local variable with `if (x == null) return ...;`, or write `x ?? other` or `x?.field`. A test stored in a variable does not count.
- **Text.** Only single quotes interpolate: `'$name'`, `'${a.b}'`. `"$name"` prints the dollar sign, without an error.
- **Enum abstract.** Its constants need no prefix where the type is known: `status: Draft`. A `String` becomes one only through a function of yours, such as `switch text { case "low": Low; case _: null; }`.
- **Record classes.** `@:structInit` lets you write `{count: 3}` where the class is expected; other fields keep their defaults.
- **Everything is an expression.** `switch` and `if` return values. `switch` has no `break`, and must name every case of an enum.
- **Imports.** Haxe finds a class of the same or a parent package without an import, when its file has its name. `markup/import.hx` and `editor/import.hx` hold the imports of their packages.
- **Numbers.** `Int` has 32 bits, and `/` gives a `Float`: use `Std.int(a / b)`. `Std.parseInt` gives `Null<Int>`.

## Tests

A test is a public static function without parameters, in a class whose name ends with `Test`. It fails when it throws; there is no assertion library. `wphx test` has no WordPress, so a test cannot call an `extern`, `Posts`, `SiteInfo`, the markup package or the editor package. For a rule that also runs in the browser, use `wphx test --targets interp,php,node`: PHP and JavaScript differ, such as on the length of an emoji.

```haxe
// test/{{PATH}}/TasksTest.hx
package {{PACKAGE}};

final class TasksTest {
	public static function cleanLineTrims():Void {
		final line = Tasks.cleanLine("  Buy milk ");
		if (line != "Buy milk") {
			throw new haxe.Exception('expected Buy milk, got $line');
		}
	}
}
```
