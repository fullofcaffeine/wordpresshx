package semantics;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/** Adds `static function echo(seed:String):String` that calls a closure whose parameter is named `this`. **/
class AddThisClosureParameter {
	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		final position = Context.currentPos();
		final closure = {
			expr: EFunction(FAnonymous, {
				args: [{name: "this", type: macro :String}],
				ret: macro :String,
				expr: macro return suffix
			}),
			pos: position
		};
		fields.push({
			name: "echo",
			access: [APublic, AStatic],
			pos: position,
			kind: FFun({
				args: [{name: "seed", type: macro :String}],
				ret: macro :String,
				expr: macro {
					final suffix = "!";
					final shout = $closure;
					return shout(seed);
				}
			})
		});
		return fields;
	}
}
#end
