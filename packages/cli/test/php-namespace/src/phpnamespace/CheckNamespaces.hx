package phpnamespace;

import wordpresshx.plan.PhpTargetRules;

/**
	Hand-written slugs against the PHP namespace that a plugin or a theme gets
	when its declaration names none (`PhpTargetRules.defaultNamespace`,
	`PhpTargetRules.defaultThemeNamespace`), and
	hand-written namespaces against `PhpTargetRules.validNamespace`.

	The expectations follow PHP 7.4.33, checked with `php -l`: it does not
	accept a keyword of the PHP manual's List of Keywords as a part of a
	namespace name, nor `self` or `parent` as a whole namespace name
	("Cannot use 'Self' as namespace name"), but accepts the type names
	(`String\Theory`) and `Self` or `Parent` in a longer name. `match`
	(PHP 8.0) and `readonly` (PHP 8.1) are keywords that PHP 7.4 and 8.4
	accept in a namespace, but reflaxe.php refuses them, so they are
	treated as reserved. A slug word that is reserved gets `_` after it,
	as `Class_` in the PHP-Parser library. The WordPress coding standard
	requires a capital P in a WordPress namespace segment. The check that `validNamespace`
	accepts each derived namespace is an invariant of the code, not an
	oracle of PHP.

	packages/cli/scripts/test.sh runs it on the Haxe interpreter; it exits 1
	and names every case that is judged wrongly. Run from packages/cli:

		haxe -cp project-api -cp test/php-namespace/src -main phpnamespace.CheckNamespaces --interp
**/
final class CheckNamespaces {
	static final DEFAULTS:Array<{slug:String, namespace:String}> = [
		// The WordPress PHP standard checks the spelling of namespace parts as well as public text.
		{slug: "wordpress-hx-demo", namespace: "WordPress\\Hx\\Demo"},
		{slug: "my-wordpress", namespace: "My\\WordPress"},
		{slug: "wordpresshx-demo", namespace: "Wordpresshx\\Demo"},
		{slug: "recipe-cards", namespace: "Recipe\\Cards"},
		{slug: "hook-tracer", namespace: "Hook\\Tracer"},
		{slug: "quiet-press", namespace: "Quiet\\Press"},
		{slug: "acme", namespace: "Acme"},
		{slug: "classic-press", namespace: "Classic\\Press"},
		{slug: "listing-tools", namespace: "Listing\\Tools"},
		{slug: "newsletter", namespace: "Newsletter"},
		{slug: "news-feed", namespace: "News\\Feed"},
		{slug: "printer-friendly", namespace: "Printer\\Friendly"},
		{slug: "string-theory", namespace: "String\\Theory"},
		{slug: "null-island", namespace: "Null\\Island"},
		{slug: "enum-tools", namespace: "Enum\\Tools"},
		{slug: "mixed-media", namespace: "Mixed\\Media"},
		// `self` and `parent` are refused only as the whole name.
		{slug: "self-help", namespace: "Self\\Help"},
		{slug: "parent-portal", namespace: "Parent\\Portal"},
		{slug: "acme-self", namespace: "Acme\\Self"},
		// A word that starts with a digit gets `P` in front.
		{slug: "2fa-tools", namespace: "P2fa\\Tools"},
		{slug: "web-3", namespace: "Web\\P3"},
		{slug: "site-2024-edition", namespace: "Site\\P2024\\Edition"},
		// A word that PHP reserves gets `_` after it, wherever it is in the slug.
		{slug: "class-1", namespace: "Class_\\P1"},
		{slug: "echo-press", namespace: "Echo_\\Press"},
		{slug: "print-shop", namespace: "Print_\\Shop"},
		{slug: "list-maker", namespace: "List_\\Maker"},
		{slug: "new-site", namespace: "New_\\Site"},
		{slug: "static-pages", namespace: "Static_\\Pages"},
		{slug: "default-theme", namespace: "Default_\\Theme"},
		{slug: "global-news", namespace: "Global_\\News"},
		{slug: "fn-tools", namespace: "Fn_\\Tools"},
		{slug: "match-day", namespace: "Match_\\Day"},
		{slug: "readonly-mode", namespace: "Readonly_\\Mode"},
		{slug: "quiet-list", namespace: "Quiet\\List_"},
		{slug: "my-class-notes", namespace: "My\\Class_\\Notes"},
		{slug: "do-or-die", namespace: "Do_\\Or_\\Die_"},
		{slug: "insteadof-3", namespace: "Insteadof_\\P3"},
		{slug: "class", namespace: "Class_"},
		{slug: "namespace", namespace: "Namespace_"},
		// A slug of the one word `self` or `parent` would be the whole name.
		{slug: "self", namespace: "Self_"},
		{slug: "parent", namespace: "Parent_"}
	];

	/**
		A theme's namespace is not its plugin namesake's, nor that of a plugin
		whose slug ends with `theme`, in any letter case (wordpresshx-fg9p).
	**/
	static final THEME_DEFAULTS:Array<{slug:String, namespace:String}> = [
		{slug: "wordpress-hx-demo", namespace: "WordPress\\Hx\\Demo_Theme"},
		{slug: "my-wordpress", namespace: "My\\WordPress_Theme"},
		{slug: "quiet-press", namespace: "Quiet\\Press_Theme"},
		{slug: "acme", namespace: "Acme_Theme"},
		{slug: "quiet-theme", namespace: "Quiet\\Theme_Theme"},
		{slug: "web-3", namespace: "Web\\P3_Theme"},
		{slug: "list-maker", namespace: "List_\\Maker_Theme"},
		// With `_Theme` after it, the last word is not one that PHP reserves.
		{slug: "quiet-list", namespace: "Quiet\\List_Theme"},
		{slug: "class", namespace: "Class_Theme"},
		{slug: "self", namespace: "Self_Theme"}
	];

	static final NAMESPACES:Array<{namespace:String, valid:Bool}> = [
		{namespace: "Recipe\\Cards", valid: true},
		{namespace: "Acme\\Classic", valid: true},
		{namespace: "Acme\\Class_", valid: true},
		{namespace: "Self\\Help", valid: true},
		{namespace: "Acme\\Parent", valid: true},
		{namespace: "Acme\\String", valid: true},
		{namespace: "Acme\\Class", valid: false},
		// Keywords ignore letter case.
		{namespace: "Acme\\CLASS", valid: false},
		{namespace: "List\\Maker", valid: false},
		{namespace: "Acme\\Echo\\Markup", valid: false},
		{namespace: "Acme\\Fn", valid: false},
		{namespace: "Match\\Day", valid: false},
		{namespace: "Acme\\Readonly", valid: false},
		{namespace: "__CLASS__", valid: false},
		{namespace: "Acme\\__halt_compiler", valid: false},
		{namespace: "Self", valid: false},
		{namespace: "PARENT", valid: false},
		{namespace: "Self_", valid: true},
		// Not PHP names at all.
		{namespace: "acme", valid: false},
		{namespace: "Acme\\", valid: false},
		{namespace: "", valid: false}
	];

	static function main():Void {
		final wrong:Array<String> = [];
		for (item in DEFAULTS) {
			final actual = PhpTargetRules.defaultNamespace(item.slug);
			if (actual != item.namespace) {
				wrong.push("slug " + item.slug + " gives " + actual + ", expected " + item.namespace);
			}
			if (!PhpTargetRules.validNamespace(actual)) {
				wrong.push("slug " + item.slug + " gives " + actual + ", which validNamespace refuses");
			}
		}
		for (item in THEME_DEFAULTS) {
			final actual = PhpTargetRules.defaultThemeNamespace(item.slug);
			if (actual != item.namespace) {
				wrong.push("theme slug " + item.slug + " gives " + actual + ", expected " + item.namespace);
			}
			if (!PhpTargetRules.validNamespace(actual)) {
				wrong.push("theme slug " + item.slug + " gives " + actual + ", which validNamespace refuses");
			}
			for (plugin in [item.slug, item.slug + "-theme", item.slug + "theme"]) {
				if (PhpTargetRules.defaultNamespace(plugin).toLowerCase() == actual.toLowerCase()) {
					wrong.push("the theme " + item.slug + " and the plugin " + plugin + " share the namespace " + actual);
				}
			}
		}
		for (item in NAMESPACES) {
			if (PhpTargetRules.validNamespace(item.namespace) != item.valid) {
				wrong.push("namespace " + item.namespace + " should be " + (item.valid ? "valid" : "refused"));
			}
		}
		if (wrong.length > 0) {
			Sys.println(wrong.join("\n"));
			Sys.exit(1);
		}
		Sys.println("PHP namespaces: "
			+ (DEFAULTS.length + THEME_DEFAULTS.length)
			+ " slugs and "
			+ NAMESPACES.length
			+ " namespaces judged as written");
	}
}
