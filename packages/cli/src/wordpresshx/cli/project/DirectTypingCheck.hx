package wordpresshx.cli.project;

import haxe.Timer;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.child_process.ChildProcess as NodeChildProcess;
import js.node.child_process.ChildProcess.ChildProcessEvent;
import wordpresshx.cli.NodeGlobals;

/**
	The project's typing compile without the compile server, run in the
	background after the server reported a typing error, so that the error
	reaches the developer first. It reads the live project, so DevEngine
	must check that the inputs still match before relying on a pass.

	It writes the compile-time API and its plan below a new temporary
	directory (PluginMacroRuntime.prepare), so it cannot race the server or
	the next build, and it runs in its own process group, so that a cancel
	stops the Haxe binary that the Lix shim starts too. `finished` is called
	once, with whether the direct compile passed, unless the check was
	cancelled first; a check that could not start, was stopped or ran out of
	time counts as not passed (no evidence against the server).
**/
class DirectTypingCheck {
	static inline final TIMEOUT_MS = 120000;

	/** How long a stopped check's processes get to exit on SIGTERM before SIGKILL, as DeferredPhpQualityRun. */
	static inline final STOP_GRACE_MS = 3000;

	final child:NodeChildProcess;
	final invocation:PluginMacroInvocation;
	final finished:Bool->Void;
	final timer:Timer;
	var killTimer:Null<Timer> = null;
	var ended = false;
	var cancelled = false;
	var stopped = false;

	public static function start(context:ProjectContext, finished:Bool->Void):DirectTypingCheck {
		final invocation = PluginMacroRuntime.prepare(context);
		final arguments = PluginMacroRuntime.compilerArguments(invocation).concat(CompilerRunner.serverArguments(context)).concat([CompilerRunner.HXML_PATH]);
		final child = try {
			ChildProcess.spawn("haxe", arguments, {
				cwd: context.bootstrap.root,
				detached: NodeGlobals.process().platform != "win32",
				stdio: "ignore"
			});
		} catch (failure:haxe.Exception) {
			PluginMacroRuntime.discard(invocation);
			throw failure;
		}
		return new DirectTypingCheck(child, invocation, finished);
	}

	function new(child:NodeChildProcess, invocation:PluginMacroInvocation, finished:Bool->Void) {
		this.child = child;
		this.invocation = invocation;
		this.finished = finished;
		child.once(ChildProcessEvent.Error, (_:Error) -> end(null));
		child.once(ChildProcessEvent.Close, (code:Null<Int>, _:Null<String>) -> end(code));
		timer = Timer.delay(stop, TIMEOUT_MS);
	}

	/**
		SIGKILL to the check's process group at once, for an exit that does not wait for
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

	/** Stop the check; `finished` is then never called. */
	public function cancel():Void {
		if (ended) {
			return;
		}
		cancelled = true;
		stop();
	}

	function stop():Void {
		stopped = true;
		signal("SIGTERM");
		if (killTimer == null) {
			killTimer = Timer.delay(() -> signal("SIGKILL"), STOP_GRACE_MS);
		}
	}

	function signal(name:String):Void {
		final pid = child.pid;
		try {
			if (NodeGlobals.process().platform != "win32" && pid != null) {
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
		final kill = killTimer;
		if (kill != null) {
			kill.stop();
		}
		try {
			PluginMacroRuntime.discard(invocation);
		} catch (_:haxe.Exception) {}
		if (!cancelled) {
			finished(!stopped && status == 0);
		}
	}
}
