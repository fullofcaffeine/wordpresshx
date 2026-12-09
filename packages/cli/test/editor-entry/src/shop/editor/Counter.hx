package shop.editor;

import wordpress.hx.gutenberg.data.DataStore;
import wordpress.hx.gutenberg.data.DataStores;
import wordpress.hx.gutenberg.data.StoreKey;
import wordpress.hx.gutenberg.data.TypedDataStore;

typedef CounterAction = {
	final type:String;
}

/** A store and the function the editor script calls when it loads. */
final class Counter {
	public static final store:TypedDataStore<Int, CounterAction> = DataStore.define(StoreKey.literal("shop/counter"), 0,
		(state:Int, _:CounterAction) -> state + 1);

	public static final count = 0;

	public static function watch():Void {
		DataStores.subscribe(store, () -> {});
	}

	public static function watchWith(label:String):Void {}

	static function hidden():Void {}
}
