package wordpresshx.cli.project;

import wordpresshx.cli.Content;
import wordpresshx.plan.PluginPlan;

/** Stable package-specific namespace derived from authenticated Haxe identity. */
class PluginPrivateRuntimeIdentity {
	public static inline final SCHEMA = "wordpress-hx.private-runtime.v1";
	public static inline final MODULE_ID = "plugin";
	static final PREFIX = ~/^wphx_internal\.p[0-9a-f]{24}$/;

	public final projectId:String;
	public final moduleId:String;
	public final derivationSha256:String;
	public final prefix:String;
	public final prefixPath:String;

	/** The PHP class of each Haxe class that stock Haxe wrote; empty before the compile. */
	final phpClasses:Map<String, String>;

	public static function derive(plan:PluginPlan):PluginPrivateRuntimeIdentity {
		final derivationSha256 = Content.digest(SCHEMA + "\x00" + plan.slug + "\x00" + MODULE_ID);
		final prefix = "wphx_internal.p" + derivationSha256.substr(0, 24);
		if (!PREFIX.match(prefix)) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "derived private PHP namespace is outside the accepted identity contract", 6,
				"private-php-emission");
		}
		return new PluginPrivateRuntimeIdentity(plan.slug, MODULE_ID, derivationSha256, prefix, []);
	}

	/** The same identity, with the PHP class of each compiled Haxe class. */
	public function compiled(phpClasses:Map<String, String>):PluginPrivateRuntimeIdentity {
		return new PluginPrivateRuntimeIdentity(projectId, moduleId, derivationSha256, prefix, phpClasses);
	}

	function new(projectId:String, moduleId:String, derivationSha256:String, prefix:String, phpClasses:Map<String, String>) {
		this.projectId = projectId;
		this.moduleId = moduleId;
		this.derivationSha256 = derivationSha256;
		this.prefix = prefix;
		this.prefixPath = prefix.split(".").join("/");
		this.phpClasses = phpClasses;
	}

	/**
		The PHP class of a Haxe class. Haxe adds `_hx` to a package or class
		name that PHP reserves: the class `Books` of the package `reading.list`
		is `reading\list_hx\Books`. So the name that Haxe wrote comes first; a
		class of Haxe's own library that `wphx` names in PHP, such as
		`Array_hx`, has none here.
	**/
	public function phpClass(className:String):String {
		final written = phpClasses.get(className);
		return written != null ? written : prefix.split(".").join("\\") + "\\" + className.split(".").join("\\");
	}
}
