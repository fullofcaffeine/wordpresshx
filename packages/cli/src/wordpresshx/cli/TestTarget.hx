package wordpresshx.cli;

/** What `wphx test` can run a project's tests on, by the name that `--targets` takes and the output shows. **/
enum abstract TestTarget(String) to String {
	/** The Haxe interpreter. **/
	var Interp = "interp";

	/** PHP from Haxe's own PHP compiler, which also compiles a plugin's callbacks, run with the `php` on PATH. **/
	var Php = "php";

	/** JavaScript from Genes, which also compiles a plugin's editor code, run with the Node that runs wphx. **/
	var Node = "node";

	/** `interp,php,node` as targets, or null when a name is unknown or given twice. **/
	public static function parse(value:String):Null<Array<TestTarget>> {
		final targets:Array<TestTarget> = [];
		for (name in value.split(",")) {
			final target = switch name {
				case "interp": Interp;
				case "php": Php;
				case "node": Node;
				case _: return null;
			};
			if (targets.contains(target)) {
				return null;
			}
			targets.push(target);
		}
		return targets;
	}
}
