package wordpresshx.cli.project;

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

/** The verdict of a deferred gate that ran to the end. */
enum DeferredPhpQualityOutcome {
	/** The gate passed; the result carries the receipt to store. */
	Passed(result:PluginPhpQualityResult);

	/** The gate failed or did not finish in time; the failure names the tool's findings. */
	Failed(failure:CliFailure);
}

/**
	One background run of the pinned gate. `finished` is called once when
	the process ends, with its exit status (-1 when it could not start or was
	stopped by a signal) and its output, unless the run was cancelled first.
**/
class DeferredPhpQualityRun {
	/** The identity of the PHP this run checks (`DeferredPhpQuality.stage`). */
	public final stage:String;

	public var finished:Null<(status:Int, stdout:String, stderr:String) -> Void> = null;

	/** Called once when the process ends, also after a cancel: removes the run's private files. */
	public var cleanup:Null<Void->Void> = null;

	public var timedOut(default, null) = false;
	public var cancelled(default, null) = false;

	final child:NodeChildProcess;
	final timer:Timer;
	var stdout = "";
	var stderr = "";
	var ended = false;

	public function new(child:NodeChildProcess, stage:String, timeoutMs:Int) {
		this.child = child;
		this.stage = stage;
		final dataEvent:Event<String->Void> = "data";
		child.stdout.setEncoding("utf8");
		child.stdout.on(dataEvent, chunk -> stdout += chunk);
		child.stderr.setEncoding("utf8");
		child.stderr.on(dataEvent, chunk -> stderr += chunk);
		child.once(ChildProcessEvent.Error, (_:Error) -> end(-1));
		child.once(ChildProcessEvent.Close, (code:Null<Int>, _:Null<String>) -> end(code == null ? -1 : code));
		timer = Timer.delay(() -> {
			timedOut = true;
			stop();
		}, timeoutMs);
	}

	/** Stop the run and its PHP processes; `finished` is then never called. */
	public function cancel():Void {
		if (ended) {
			return;
		}
		cancelled = true;
		stop();
	}

	function stop():Void {
		final pid = child.pid;
		try {
			if (NodeGlobals.process().platform != "win32" && pid != null) {
				// The run has its own process group: stop run.php and the tools it started.
				NodeGlobals.process().kill(-pid, "SIGTERM");
			} else {
				child.kill("SIGTERM");
			}
		} catch (_:Error) {
			// The group has already exited.
		}
	}

	function end(status:Int):Void {
		if (ended) {
			return;
		}
		ended = true;
		timer.stop();
		final remove = cleanup;
		if (remove != null) {
			remove();
		}
		final callback = finished;
		if (!cancelled && callback != null) {
			callback(status, stdout, stderr);
		}
	}
}
