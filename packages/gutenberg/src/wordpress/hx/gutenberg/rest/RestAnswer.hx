package wordpress.hx.gutenberg.rest;

/** The answer that `wordpresshx.WordPress.Rest.call` waits for: a native promise. */
@:ts.type("Promise<$0>")
extern class RestAnswer<Answer> {
	/** Run one of the two when the request ends. Both are required, so that no failure passes unseen. */
	public function then(answered:Answer->Void, failed:RestError->Void):Void;
}
