import wordpresshx._internal.PluginErrors;

/**
	Prints every entry of `wordpresshx._internal.PluginErrors` in order, one
	line each: the code, the summary and the fix template, separated by
	tabs; then each retired code as `retired` and the code.
	`packages/cli/scripts/plugin-error-codes.py` runs it on the Haxe
	interpreter, checks the entries, and makes the CLI README's table of codes
	from them.
**/
final class PrintErrorCodes {
	static function main():Void {
		for (error in PluginErrors.all) {
			Sys.println(error.code + "\t" + error.summary + "\t" + error.fix);
		}
		for (code in PluginErrors.retired) {
			Sys.println("retired\t" + code);
		}
	}
}
