package fixture.editor;

import wordpress.hx.gutenberg.data.DataStore;
import wordpress.hx.gutenberg.data.StoreKey;
import wordpress.hx.gutenberg.data.TypedDataStore;

typedef BoardAction = {
	final type:String;
}

/** Browser code: a store and a function that runs when the editor script loads, which the server compiles see as stubs. */
final class Board {
	public static final store:TypedDataStore<Int, BoardAction> = DataStore.define(StoreKey.literal("hook-tracer/board"), 0,
		(state:Int, _:BoardAction) -> state);

	public static function watch():Void {}

	static function hidden():Void {}
}
