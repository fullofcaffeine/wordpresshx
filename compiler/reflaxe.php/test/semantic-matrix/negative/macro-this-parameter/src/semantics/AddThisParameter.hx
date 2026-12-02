package semantics;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/** Adds `static function echo(this:String):String`. **/
class AddThisParameter {
	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		fields.push({
			name: "echo",
			access: [APublic, AStatic],
			pos: Context.currentPos(),
			kind: FFun({
				args: [{name: "this", type: macro :String}],
				ret: macro :String,
				expr: macro return "echo"
			})
		});
		return fields;
	}
}
#end
