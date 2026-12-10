package wordpresshx.cli;

import wordpresshx.cli.closedjson.JsonValue;

/**
	Names the absolute paths of this machine for machine output, as
	MachinePaths does (ADR-016). `CliFailure` holds one through this
	interface, so that it uses no Node API: the Haxe interpreter types
	`CliFailure` in the adapter tests.
**/
interface PathNames {
	/** `value` with each absolute path of this machine in it named for machine output. */
	function text(value:String):String;

	/** `value` with `text` applied to every string in it; names of fields stay as they are. */
	function json(value:JsonValue):JsonValue;
}
