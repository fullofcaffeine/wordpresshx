package contracts;

import wordpresshx.WordPress;

/** Prints the reviewed hook contract table that the wphx plan reader uses. */
final class PrintContracts {
	static function main():Void {
		for (row in Hooks.contracts()) {
			Sys.println(row.name + " " + row.kind + " (" + row.parameters.join(",") + ") " + row.result);
		}
	}
}
