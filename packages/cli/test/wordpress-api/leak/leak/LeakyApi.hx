package leak;

/**
	A public signature that names a PHP type. The neutrality check compiles
	wordpresshx.api for the Haxe interpreter; this module, compiled the same
	way, shows that such a signature fails there.
**/
final class LeakyApi {
	public static function raw():Null<php.NativeArray> {
		return null;
	}
}
