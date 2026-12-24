package todo.lab;

import todo.lab.TodoDomain.SyncResult;
import todo.lab.TodoDomain.SyncStatus;
import todo.lab.TodoDomain.TodoPriority;

/**
	`wphx test` (`npm test`) runs each public static function here on the
	Haxe interpreter; a test fails when it throws. The editor script runs the
	same reducer and selector as JavaScript in the block editor, and
	`wphx test --targets interp,node` runs these tests as JavaScript too.
**/
final class TodoDomainTest {
	public static function toggleCompletesATaskAndKeepsTheOldState():Void {
		final initial = TodoDomain.initial();
		equal(2, TodoDomain.remaining(initial));
		final toggled = TodoDomain.reduce(initial, TodoDomain.toggleTask("invite-review"));
		equal(1, TodoDomain.remaining(toggled));
		equal(false, initial.tasks[1].complete);
		equal(1, toggled.revision);
	}

	public static function reviewAndPriorityChange():Void {
		final review = TodoDomain.reduce(TodoDomain.initial(), TodoDomain.toggleReview());
		equal(true, review.reviewRequired);
		final focused = TodoDomain.reduce(review, TodoDomain.cyclePriority());
		equal(TodoPriority.Focused, focused.priority);
		equal(2, focused.revision);
	}

	public static function failedSyncRecovers():Void {
		final loading = TodoDomain.reduce(TodoDomain.initial(), TodoDomain.syncStarted());
		equal(SyncStatus.Loading, loading.syncStatus);
		final failed = TodoDomain.reduce(loading, TodoDomain.syncFailed(SyncResult.OfflineRehearsal));
		equal(SyncStatus.Error, failed.syncStatus);
		equal(SyncResult.OfflineRehearsal, failed.syncResult);
		final recovered = TodoDomain.reduce(failed, TodoDomain.syncSucceeded(SyncResult.PreviewSynchronized));
		equal(SyncStatus.Ready, recovered.syncStatus);
		equal(SyncResult.PreviewSynchronized, recovered.syncResult);
	}

	static function equal<T>(expected:T, actual:T):Void {
		if (actual != expected) {
			throw new haxe.Exception('expected ${expected}, received ${actual}');
		}
	}
}
