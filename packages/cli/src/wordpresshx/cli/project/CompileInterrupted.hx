package wordpresshx.cli.project;

import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.CliFailure;

/**
	A Haxe compile of a build ended by a signal from outside wphx, not by its
	time limit (which `spawnSync` reports as an error). Ctrl-C in a terminal
	sends SIGINT to every process of the terminal's foreground job, so it ends
	the running compile as well as `wphx dev`, whose own handler runs only
	once the synchronous build returns. The build then stops at once: no
	probe of the compile server, no direct compile in its place.
**/
class CompileInterrupted extends CliFailure {
	/**
		What Haxe 4.3.7 prints when SIGINT ends a compile: it turns SIGINT into
		OCaml's `Sys.Break`, so the compile exits with a status (1 when direct, 2
		as a client of a compile server) and this line, not by the signal.
	**/
	static final BREAK_LINES = ["Stdlib.Sys.Break", "Fatal error: exception Stdlib.Sys.Break"];

	public function new(signal:String) {
		super("WPHX2105", "the Haxe compile of this build was stopped by " + signal + "; the last published generation stays live", 130,
			"haxe-typing-and-plan", null, ["No action required: the next build compiles again."]);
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
