package server_hxx;

/**
	A project class that happens to be named Std. Server HXX must still turn
	an Int into text with Haxe's own Std, never with this class.
**/
class Std {
	public static function string(value:Int):String {
		return "forged";
	}
}
