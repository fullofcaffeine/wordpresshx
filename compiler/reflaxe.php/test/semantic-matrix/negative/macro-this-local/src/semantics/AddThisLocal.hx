package semantics;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/** Adds `static function echo(seed:String):String` whose body declares a local named `this`. **/
class AddThisLocal {
	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		final position = Context.currentPos();
		final declaration = {expr: EVars([{name: "this", type: macro :String, expr: macro "local"}]), pos: position};
		fields.push({
			name: "echo",
			access: [APublic, AStatic],
			pos: position,
			kind: FFun({
				args: [{name: "seed", type: macro :String}],
				ret: macro :String,
				expr: macro {
					$declaration;
					return seed;
				}
			})
		});
		return fields;
	}
}
#end
