package wordpresshx.cli.project;

import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.PluginBootstrapPlan;
import wordpress.hx.compiler.php.profile.PluginHeader;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

/** What the PHP emitter derives from a plugin plan: the plugin header, the PHP namespace, and PHP source ranges. */
class PluginPhpTarget {
	/** The file that starts a plugin's private runtime, which its loader and its `uninstall.php` require. */
	public static inline final RUNTIME_PATH = "includes/runtime.php";

	/**
		The main plugin file's header, at the WordPress and PHP floor of the
		wp70-release profile. The plan says "no update server" with its own
		value; the header writes it as the PHP profile's `Update URI: false`.
		It names no `Domain Path`: wphx puts no translation files into a
		plugin, and WordPress.org refuses the name of a missing folder.
	**/
	public static function header(plan:PluginPlan):PluginHeader {
		final updateUri = plan.updateUri == PluginPlanRules.NO_UPDATE_URI ? PluginHeader.NO_UPDATE_URI : plan.updateUri;
		return new PluginHeader(plan.name, plan.description, plan.version, PluginBootstrapPlan.REQUIRES_WORDPRESS, PluginBootstrapPlan.REQUIRES_PHP,
			plan.author, plan.license, plan.slug, null, false, null, null, null, updateUri);
	}

	/** The relative PHP namespace of the plugin's generated classes. */
	public static function namespace(plan:PluginPlan):PhpQualifiedName {
		return PhpQualifiedName.relative(plan.php.namespace);
	}

	/** The PHP source range of a plan source range. */
	public static function source(range:PluginSourceRange):PhpSourceRange {
		return PhpSourceRange.at(range.path, range.startLine, range.startColumn, range.endLine, range.endColumn);
	}
}
