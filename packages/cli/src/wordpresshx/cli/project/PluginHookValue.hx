package wordpresshx.cli.project;

/** Closed Haxe value types that a generated native hook adapter can declare. */
enum PluginHookValue {
	HookString;
	HookInt;
	HookBool;
	HookVoid;

	/**
		`ServerMarkup` returned by a filter callback of the markup package,
		which reflaxe.php compiled with server HXX. WordPress receives it as the
		already escaped PHP string. Never a parameter type: a PHP caller can
		pass any string.
	**/
	HookMarkup;
}
