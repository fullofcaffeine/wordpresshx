package semantics;

/**
	A build macro adds a method that declares a local named `this`. Haxe
	accepts it, but PHP refuses to assign `$this`, so the build must stop.
**/
@:build(semantics.AddThisLocal.build())
class Main {
	public static function main():Void {
		Sys.println("macro-this-local:stock-pass");
	}
}
