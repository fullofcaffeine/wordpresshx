package wordpress.hx.gutenberg.rest;

/** What kept a route's answer from its caller. */
enum abstract RestErrorKind(String) {
	/** WordPress or the route answered with an error, such as `rest_forbidden`: `status`, `code` and `message` are its own. */
	final WordPress = "wordpress";

	/** The answer is no JSON, or not of the handler's type. */
	final Answer = "answer";

	/** No answer came. */
	final Network = "network";

	/** Nothing was sent: a path value is empty, `.` or `..`, or has a slash that the route does not take. */
	final Value = "value";
}

/** A request of `Rest.use` or `Rest.call` that got no answer of the handler's type. */
@:ts.type("Error & { kind: string; status?: number; code?: string }")
extern class RestError {
	final kind:RestErrorKind;

	/**
		For `WordPress`, `Network` and an answer that is no JSON, a text of
		WordPress or the route, in the user's language where it is
		translated. The others are English, for the developer.
	**/
	final message:String;

	/** The HTTP status, when WordPress answered. */
	final status:Null<Int>;

	/** WordPress's error code, such as `rest_forbidden`. */
	final code:Null<String>;
}
