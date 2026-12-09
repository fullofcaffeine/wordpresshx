package todo.lab.editor;

import todo.lab.TodoDomain.TodoAction;
import todo.lab.TodoDomain.TodoState;
import todo.lab.TodoDomain.SyncResult;
import wordpress.hx.gutenberg.data.DataStore;
import wordpress.hx.gutenberg.data.DataStores;
import wordpress.hx.gutenberg.data.DataPromise;
import wordpress.hx.gutenberg.data.StoreKey;
import wordpress.hx.gutenberg.data.TypedDataStore;

/**
	The lab's store and the names the sidebar uses for it. Site.hx registers
	`store` with `Editor.store` and calls `watch` with `Editor.onLoad`, after
	the store is registered.
**/
class TodoStore {
	static final key = StoreKey.literal("todo-lab/board");

	/** The typed store: `DataStore.define` checks the reducer against the state and the closed action type. */
	public static final store:TypedDataStore<TodoState, TodoAction> = DataStore.define(key, TodoDomain.initial(), TodoDomain.reduce);

	static var observedChanges = 0;

	/** Count the store's changes, which the sidebar's footer shows; the store must still hold its initial snapshot. */
	public static function watch():Void {
		if (snapshot().revision != 0) {
			throw "Todo data store did not register with its declared initial snapshot.";
		}
		DataStores.subscribe(store, () -> observedChanges += 1);
	}

	public static inline function snapshot():TodoState {
		return DataStores.snapshot(store);
	}

	public static inline function useSnapshot():TodoState {
		return DataStores.useSnapshot(store);
	}

	public static inline function useCommands():TodoCommands {
		return new TodoCommands(DataStores.useSender(store));
	}

	public static inline function subscriptionCount():Int {
		return observedChanges;
	}

	public static inline function cyclePriority():Void {
		DataStores.send(store, TodoDomain.cyclePriority());
	}

	public static inline function remaining(state:TodoState):Int {
		return TodoDomain.remaining(state);
	}
}

class TodoCommands {
	private final send:TodoAction->DataPromise<TodoAction>;

	public function new(send:TodoAction->DataPromise<TodoAction>) {
		this.send = send;
	}

	public inline function toggleTask(taskId:String):Void {
		send(TodoDomain.toggleTask(taskId));
	}

	public inline function toggleReview():Void {
		send(TodoDomain.toggleReview());
	}

	public function rehearseSync(shouldSucceed:Bool):Void {
		send(TodoDomain.syncStarted()).then(_ -> {
			js.Browser.window.setTimeout(() -> {
				if (shouldSucceed) {
					send(TodoDomain.syncSucceeded(SyncResult.PreviewSynchronized));
				} else {
					send(TodoDomain.syncFailed(SyncResult.OfflineRehearsal));
				}
			}, 350);
		});
	}
}
