#if macro
import haxe.macro.Context;
import reflaxe.ReflectCompiler;
import reflaxe.php.compiler.PhpCompiler;

/** Exercise late typing and a malformed repeated delivery in one compiler request. */
class TypingPasses {
	public static function loadLater():Void {
		var loaded = false;
		Context.onAfterTyping(_ -> {
			if (!loaded) {
				loaded = true;
				Context.getType("library.Labels");
			}
		});
	}

	/** Replay a real class through the lowerer without changing Reflaxe's global type list. */
	public static function repeat():Void {
		Context.onAfterTyping(types -> {
			for (compiler in ReflectCompiler.Compilers) {
				final php = Std.downcast(compiler, PhpCompiler);
				if (php == null) {
					continue;
				}
				for (type in types) {
					switch (type) {
						case TClassDecl(ref) if (ref.get().module == "differential.Badge"):
							php.lowerApplication([type]);
							return;
						case _:
					}
				}
			}
			Context.fatalError("expected the class-cycles fixture", Context.currentPos());
		});
	}
}
#end
