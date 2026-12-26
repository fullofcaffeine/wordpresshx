package wordpresshx.cli.project;

/**
	Whether a plugin may contain a package under the license that its
	`package.json` names: an SPDX expression of licenses whose code may be part
	of a work under version 3 of the GPL. A plugin is by default under the GPL,
	version 2 or later, so its author may give it under version 3.

	The list is short on purpose. For any other license the author decides, in
	the project's `package.json` (`ProjectPackages`).
**/
class PackageLicense {
	static final COMPATIBLE = [
		"0BSD",
		"Apache-2.0",
		"BSD-2-Clause",
		"BSD-3-Clause",
		"CC0-1.0",
		"GPL-2.0-or-later",
		"GPL-3.0-only",
		"GPL-3.0-or-later",
		"ISC",
		"LGPL-2.1-only",
		"LGPL-2.1-or-later",
		"LGPL-3.0-only",
		"LGPL-3.0-or-later",
		"MIT",
		"MIT-0",
		"MPL-2.0",
		"Unlicense",
		"Zlib"
	];

	static final TOKEN = ~/^\s*([()]|[A-Za-z0-9.+-]+)/;

	final tokens:Array<String> = [];

	/** Whether each place for a license, in the part that was read, has one. */
	var wellFormed = true;

	/** Of `A OR B` one license must be on the list, of `A AND B` both; anything that is no such expression is not compatible. */
	public static function compatible(expression:String):Bool {
		final license = new PackageLicense(expression);
		return license.either() && license.wellFormed && license.tokens.length == 0;
	}

	function new(expression:String) {
		var rest = StringTools.rtrim(expression);
		while (rest.length > 0) {
			if (!TOKEN.match(rest)) {
				tokens.resize(0);
				return;
			}
			tokens.push(TOKEN.matched(1));
			rest = TOKEN.matchedRight();
		}
	}

	function either():Bool {
		var result = both();
		while (tokens[0] == "OR") {
			tokens.shift();
			// Read the other side in any case.
			final other = both();
			result = result || other;
		}
		return result;
	}

	function both():Bool {
		var result = one();
		while (tokens[0] == "AND") {
			tokens.shift();
			final other = one();
			result = result && other;
		}
		return result;
	}

	function one():Bool {
		final token = tokens.shift();
		if (token == "(") {
			final result = either();
			wellFormed = wellFormed && tokens.shift() == ")";
			return result;
		}
		wellFormed = wellFormed && token != null && [")", "OR", "AND"].indexOf(token) < 0;
		return COMPATIBLE.indexOf(token) >= 0;
	}
}
