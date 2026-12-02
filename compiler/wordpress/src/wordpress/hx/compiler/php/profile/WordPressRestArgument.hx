package wordpress.hx.compiler.php.profile;

/** JSON-schema types a native REST route argument may declare. **/
enum WordPressRestArgumentType {
	/**
		`integer`, bounded to the signed 32-bit range of a Haxe `Int`.
		WordPress validates and converts the value before any callback runs.
	**/
	RestInt32;

	/** `string`. **/
	RestString;
}

/** One `register_rest_route` `args` entry, validated by WordPress itself. **/
class WordPressRestArgument {
	public static inline final INT32_MINIMUM = -2147483647 - 1;
	public static inline final INT32_MAXIMUM = 2147483647;

	static final NAME = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	public final name:String;
	public final type:WordPressRestArgumentType;

	public function new(name:String, type:WordPressRestArgumentType) {
		if (name == null || !NAME.match(name)) {
			throw "REST argument name must be a PHP-safe identifier: " + name;
		}
		if (type == null) {
			throw "REST argument requires a schema type: " + name;
		}
		this.name = name;
		this.type = type;
	}
}
