package wordpress.hx.gutenberg.rest;

import wordpress.hx.gutenberg.data.DataPromise;

/** The answer that `wordpresshx.WordPress.Rest.call` waits for: a native promise that fails only with a `RestError`. */
@:ts.type("Promise<$0>")
extern class RestAnswer<Answer> {
	/**
		Run one of the two when the request ends. Both are required. The
		promise is of what they return; it may fail with whatever they throw,
		so it is a `DataPromise`, which promises no type of error.
	**/
	public function then<Result>(answered:Answer->Result, failed:RestError->Result):DataPromise<Result>;
}
