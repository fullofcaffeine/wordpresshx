package wordpresshx.cli.project;

import haxe.Exception;
import haxe.Timer;
import js.lib.Error;
import js.node.child_process.ChildProcess as NodeChildProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import js.node.events.EventEmitter.Event;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.project.PluginPhpQuality.PluginPhpQualityGate;

/** A PHP quality gate that a `wphx dev` build left to run after publication (see `PluginPhpQuality.planForDevelopment`). */
class DeferredPhpQuality {
	public final emission:PluginEmission;
	public final gate:PluginPhpQualityGate;

	/** `PluginPhpQuality.stageIdentity` of the emission: which PHP the verdict will be about. */
	public final stage:String;

	/** How many changed PHP files passed `php -l` before publication. */
	public final lintedFiles:Int;

	public function new(emission:PluginEmission, gate:PluginPhpQualityGate, stage:String, lintedFiles:Int) {
		this.emission = emission;
		this.gate = gate;
		this.stage = stage;
		this.lintedFiles = lintedFiles;
	}
}

/** How a background gate run ended, unless it was cancelled. */
enum DeferredPhpQualityOutcome {
	/** The gate passed; the result carries the receipt to store. */
	Passed(result:PluginPhpQualityResult);

	/** The gate ran to the end and failed; the failure carries the tools' findings. */
	Failed(failure:CliFailure);

	/**
		There is no verdict: the gate did not finish within its time limit, or
		its process could not start or was stopped by a signal. `wphx dev` runs
		it again after the next build.
	**/
	Unfinished(failure:CliFailure);
}

/**
	One background run of the pinned gate. `finished` is called once when
	the process ends, with its exit status (null when it could not start or
	was stopped by a signal), its output and, when it could not start, why;
	unless the run was cancelled first.
**/
class DeferredPhpQualityRun {
	/** How long a stopped run's processes get to exit on SIGTERM before SIGKILL. */
	static inline final STOP_GRACE_MS = 3000;

	/** The identity of the PHP this run checks (`DeferredPhpQuality.stage`). */
	public final stage:String;

	public var finished:Null<(status:Null<Int>, stdout:String, stderr:String, startError:Null<String>) -> Void> = null;

	/** Called when the process ends, also after a cancel: removes the run's private files (retried once if it fails). */
	public var cleanup:Null<Void->Void> = null;

	public var timedOut(default, null) = false;
	public var cancelled(default, null) = false;

	final child:NodeChildProcess;
	final timer:Timer;
	var killTimer:Null<Timer> = null;
	var stdout = "";
	var stderr = "";
	var startError:Null<String> = null;
	var ended = false;

	public function new(child:NodeChildProcess, stage:String, timeoutMs:Int) {
		this.child = child;
		this.stage = stage;
		final dataEvent:Event<String->Void> = "data";
		child.stdout.setEncoding("utf8");
		child.stdout.on(dataEvent, chunk -> stdout += chunk);
		child.stderr.setEncoding("utf8");
		child.stderr.on(dataEvent, chunk -> stderr += chunk);
		child.once(ChildProcessEvent.Error, (error:Error) -> {
			startError = error.message;
			end(null);
		});
		child.once(ChildProcessEvent.Close, (code:Null<Int>, _:Null<String>) -> end(code));
		timer = Timer.delay(() -> {
			timedOut = true;
			stop();
		}, timeoutMs);
	}

	/**
		SIGKILL to the run's process group at once, for an exit that does not wait for
		the grace period of `cancel` (a second Ctrl-C). Nothing once it has ended: its group
		ID may then name another program's group.
	**/
	public function kill():Void {
		if (ended) {
			return;
		}
		cancelled = true;
		signal("SIGKILL");
	}

	/** Stop the run and its PHP processes; `finished` is then never called. */
	public function cancel():Void {
		if (ended) {
			return;
		}
		cancelled = true;
		stop();
	}

	/** SIGTERM to the run's process group, then SIGKILL to what is left of it after a grace period, as ManagedCompiler does. */
	function stop():Void {
		signal("SIGTERM");
		if (killTimer == null) {
			killTimer = Timer.delay(() -> signal("SIGKILL"), STOP_GRACE_MS);
		}
	}

	function signal(name:String):Void {
		final pid = child.pid;
		try {
			if (NodeGlobals.process().platform != "win32" && pid != null) {
				// The run has its own process group: reach run.php and the tools it started.
				NodeGlobals.process().kill(-pid, name);
			} else {
				child.kill(name);
			}
		} catch (_:Error) {
			// The group has already exited.
		}
	}

	function end(status:Null<Int>):Void {
		if (ended) {
			return;
		}
		ended = true;
		timer.stop();
		removeFiles(true);
		final callback = finished;
		if (!cancelled && callback != null) {
			callback(status, stdout, stderr, startError);
		}
	}

	/** A tool that is still exiting can write while the files are removed; then they are removed once more after the grace period. */
	function removeFiles(retry:Bool):Void {
		final remove = cleanup;
		if (remove == null) {
			return;
		}
		final again = () -> {
			if (retry) {
				Timer.delay(() -> removeFiles(false), STOP_GRACE_MS + 500);
			}
		};
		try {
			remove();
		} catch (_:Exception) {
			again();
		} catch (_:Error) {
			again();
		}
	}
}
