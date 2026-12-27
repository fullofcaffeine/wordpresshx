#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.ReflectCompiler;

/**
	Replay one dependency in Reflaxe's input after typing. The compile server
	does not reliably repeat a type on demand, so this fixture controls that
	handoff and otherwise runs the real compiler. The conflicting copy lacks
	one method, like a different selection of live fields.
**/
@:access(reflaxe.ReflectCompiler)
class RepeatType {
	public static function install(conflict:Bool):Void {
		Context.onAfterTyping(_ -> {
			final types = ReflectCompiler.haxeProvidedModuleTypes;
			for (type in types) {
				switch (type) {
					case TClassDecl(ref) if (ref.get().module == "differential.Badge"):
						types.push(conflict ? TClassDecl(withoutText(ref)) : type);
						return;
					case _:
				}
			}
			Context.fatalError("the repeated dependency was not typed", Context.currentPos());
		});
	}

	static function withoutText(ref:Ref<ClassType>):Ref<ClassType> {
		final cls = ref.get();
		final fields = cls.fields.get().filter(field -> field.name != "text");
		cls.fields = {get: () -> fields, toString: cls.fields.toString};
		return {get: () -> cls, toString: ref.toString};
	}
}
#end
