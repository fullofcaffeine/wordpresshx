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

	/**
		`boolean`. WordPress accepts `true`, `false`, `1` and `0`, in any
		letter case, and converts them to a PHP bool (`rest_is_boolean`).
	**/
	RestBoolean;

	/** `string` with an `enum` of these values, in this order: WordPress answers 400 for any other string. **/
	RestStringEnum(values:Array<String>);

	/**
		`integer` with the bounds of `RestInt32` and an `enum` of these
		values, in this order: WordPress answers 400 for any other integer.
		The bounds refuse text such as `1e400`, which `rest_is_integer`
		accepts and `(int)` would turn into 0.
	**/
	RestIntEnum(values:Array<Int>);
}

/** Whether a request must send an argument, and what WordPress gives a request that leaves it out. **/
enum WordPressRestArgumentPresence {
	/** Neither `required` nor `default`: the request may leave the argument out. **/
	RestOptional;

	/** `'required' => true`: WordPress answers 400 `rest_missing_callback_param` without it. **/
	RestRequired;

	/** `'default' => value` of a string type. **/
	RestDefaultString(value:String);

	/** `'default' => value` of an integer type. **/
	RestDefaultInt(value:Int);

	/** `'default' => value` of the boolean type. **/
	RestDefaultBool(value:Bool);
}

/** One `register_rest_route` `args` entry, validated by WordPress itself. **/
class WordPressRestArgument {
	public static inline final INT32_MINIMUM = -2147483647 - 1;
	public static inline final INT32_MAXIMUM = 2147483647;

	static final NAME = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	public final name:String;
	public final type:WordPressRestArgumentType;
	public final presence:WordPressRestArgumentPresence;

	public function new(name:String, type:WordPressRestArgumentType, presence:WordPressRestArgumentPresence = RestOptional) {
		if (name == null || !NAME.match(name)) {
			throw "REST argument name must be a PHP-safe identifier: " + name;
		}
		if (type == null || presence == null) {
			throw "REST argument requires a schema type and a presence: " + name;
		}
		final distinct = switch type {
			case RestStringEnum(values): values.length > 0 && Lambda.count([for (value in values) value => true]) == values.length;
			case RestIntEnum(values): values.length > 0 && Lambda.count([for (value in values) value => true]) == values.length;
			case RestInt32 | RestString | RestBoolean: true;
		};
		if (!distinct) {
			throw "REST argument enum must list distinct values: " + name;
		}
		if (!fits(type, presence)) {
			throw "REST argument default must be a value of its type: " + name;
		}
		this.name = name;
		this.type = type;
		this.presence = presence;
	}

	/** Whether a default is a value of the type: for an enum, one of its values. **/
	static function fits(type:WordPressRestArgumentType, presence:WordPressRestArgumentPresence):Bool {
		return switch [type, presence] {
			case [_, RestOptional | RestRequired]: true;
			case [RestString, RestDefaultString(_)] | [RestInt32, RestDefaultInt(_)] | [RestBoolean, RestDefaultBool(_)]: true;
			case [RestStringEnum(values), RestDefaultString(value)]: values.indexOf(value) >= 0;
			case [RestIntEnum(values), RestDefaultInt(value)]: values.indexOf(value) >= 0;
			case _: false;
		};
	}
}
