package wordpresshx.cli.project;

import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.CliFailure;

/**
	A step of a build (a Haxe compile, `php -l`) ended by a signal from
	outside wphx, not by its time limit (which `spawnSync` reports as an
	error). Ctrl-C in a terminal sends SIGINT to every process of the
	terminal's foreground job, so it ends the running step as well as `wphx
	dev`, whose own handler runs only once the synchronous build returns. The
	build then stops at once, with this failure instead of the step's own
	error: no probe of the compile server, no direct compile in its place.
**/
class CompileInterrupted extends CliFailure {
	/**
		What Haxe 4.3.7 prints when SIGINT ends a compile: it turns SIGINT into
		OCaml's `Sys.Break`, so the compile exits with a status (1 when direct, 2
		as a client of a compile server) and this line, not by the signal.
	**/
	static final BREAK_LINES = ["Stdlib.Sys.Break", "Fatal error: exception Stdlib.Sys.Break"];

	/** `step` names what stopped, such as "the typing compile"; `stage` is the build stage it belongs to. */
	public function new(step:String, signal:String, stage:String) {
		super("WPHX2105", step + " was stopped by " + signal + "; nothing was published, and the last published generation stays live", 130, stage, null,
			["No action required: the next build runs it again."]);
	}

	/** Throw when a signal from outside ended `step` of the build (`signalOf`). */
	public static function check(result:ChildProcessSpawnSyncResult, step:String, stage:String):Void {
		final signal = signalOf(result);
		if (signal != null) {
			throw new CompileInterrupted(step, signal, stage);
		}
	}

	/** The signal from outside that ended the compile of `result`, or null. */
	public static function signalOf(result:ChildProcessSpawnSyncResult):Null<String> {
		if (result.error != null) {
			return null;
		}
		final signal:Null<String> = result.signal;
		if (signal == "SIGINT" || signal == "SIGTERM" || signal == "SIGHUP") {
			return signal;
		}
		if (result.status != 0) {
			for (line in Std.string(result.stderr).split("\n")) {
				if (BREAK_LINES.indexOf(StringTools.trim(line)) >= 0) {
					return "SIGINT";
				}
			}
		}
		return null;
	}
}
