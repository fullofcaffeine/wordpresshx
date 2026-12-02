package semantics;

/**
	A build macro adds a static method with a parameter named `this` to an
	ordinary class. Parsed Haxe source cannot name a parameter `this`, but
	Haxe accepts one built by a macro. PHP refuses `$this` as a parameter, so
	the build must stop.
**/
@:build(semantics.AddThisParameter.build())
class Main {
	public static function main():Void {
		Sys.println("macro-this-parameter:stock-pass");
	}
}
