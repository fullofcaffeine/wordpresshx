package wordpresshx.cli.project;

import haxe.Resource;

/**
	The license file of a built plugin or theme, `third-party-licenses.txt`: the
	author's own license as the header names it, and the license text of each
	project whose code is in the built files.

	`wphx` writes parts of itself into every plugin and theme (adapters, helper
	classes, the autoloader), so the file always has the text of the GPL. The
	project's code brings parts of Haxe's standard library along, and a script
	for the browser also parts of Genes, the compiler to TypeScript. The npm
	packages in a script, and the webpack code that loads its modules, are in
	`packages`.
**/
class LicenseNotices {
	public static inline final PATH = "third-party-licenses.txt";

	static inline final RULE = "================================================================================";

	/** `haxe`: Haxe code was compiled into the files; `scripts`: they include scripts for the browser. **/
	public static function file(name:String, license:String, haxe:Bool, scripts:Bool, packages:Array<String>):PluginEmittedFile {
		final sections = (haxe ? [section("Haxe, standard library", "MIT", null,
			text("haxe-standard-library"))] : []).concat(scripts ? [section("Genes", "MIT", null, text("genes"))] : [])
			.concat(packages)
			.concat([section("WordPressHx", "GPL-2.0-or-later", null, text("gpl-2.0"))]);
		return new PluginEmittedFile(Notices, "third-party-licenses", PATH,
			name
			+ "\nLicense: "
			+ license
			+ "\n\nIt contains code from the projects below, each under its own license.\n"
			+ [for (section in sections) "\n" + section].join(""));
	}

	/** One project: its name and version, its license, its author when known, and the license's text. **/
	public static function section(title:String, license:String, author:Null<String>, text:String):String {
		return [RULE, title, "License: " + license].concat(author == null ? [] : ["Author: " + author]).concat([RULE, "", text]).join("\n");
	}

	static function text(name:String):String {
		final resource = "wordpresshx-license/" + name;
		final found = Resource.getString(resource);
		if (found == null) {
			throw new CliFailure("WPHX3305", "this wphx was built without its license text " + resource, 6, "manifest-planning");
		}
		return found;
	}
}
