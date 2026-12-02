package differential;

/**
	Interpreter model of PHP `strtoupper` for the ASCII inputs Main uses:
	every ASCII letter becomes upper case and every other byte is unchanged.
**/
class Native {
	public static function upper(value:String):String {
		return value.toUpperCase();
	}
}
