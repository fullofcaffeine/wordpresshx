package semantics;

/**
	A build macro adds a method with a String closure whose parameter is
	named `this`. Haxe accepts it, but PHP refuses `$this` as a closure
	parameter, so the build must stop.
**/
@:build(semantics.AddThisClosureParameter.build())
class Main {
	public static function main():Void {
		Sys.println("macro-this-closure-parameter:stock-pass");
	}
}
