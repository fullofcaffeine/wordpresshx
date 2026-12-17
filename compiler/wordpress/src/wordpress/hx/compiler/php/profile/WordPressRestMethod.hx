package wordpress.hx.compiler.php.profile;

/** Exact public WP_REST_Server method groups admitted by SDK-023, and the single `PUT` and `PATCH` methods. **/
enum WordPressRestMethod {
	Readable;
	Creatable;
	Editable;
	Deletable;
	AllMethods;

	/** `PUT` alone. `WP_REST_Server::EDITABLE` would also admit `POST` and `PATCH`, so it is written as the method's name. **/
	Put;

	/** `PATCH` alone, written as the method's name for the same reason as `Put`. **/
	Patch;
}

class WordPressRestMethodTools {
	/** The `WP_REST_Server` constant of the method group, or for `Put` and `Patch` the method's own name. **/
	public static function constantName(method:WordPressRestMethod):String {
		return switch (method) {
			case Readable: "READABLE";
			case Creatable: "CREATABLE";
			case Editable: "EDITABLE";
			case Deletable: "DELETABLE";
			case AllMethods: "ALLMETHODS";
			case Put: "PUT";
			case Patch: "PATCH";
		}
	}

	/** Whether `constantName` names a `WP_REST_Server` constant, rather than an HTTP method that the registration writes as a string. **/
	public static function isServerConstant(method:WordPressRestMethod):Bool {
		return switch (method) {
			case Readable | Creatable | Editable | Deletable | AllMethods: true;
			case Put | Patch: false;
		}
	}

	public static function id(method:WordPressRestMethod):String {
		return constantName(method).toLowerCase();
	}
}
