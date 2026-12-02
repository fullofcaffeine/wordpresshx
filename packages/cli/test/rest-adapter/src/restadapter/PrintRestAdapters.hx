package restadapter;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpresshx.cli.project.PluginHookParameter;
import wordpresshx.cli.project.PluginRestAdapter;
import wordpresshx.cli.project.PluginRoute;
import wordpresshx.cli.project.PluginRouteHandler;

/**
	Prints the REST adapter methods for a capability route with an Int path
	parameter, a public route without parameters, and a public route with a
	String path parameter. The registration
	(`registerRestRoutes`) is checked by the compiler profile's own test.
**/
final class PrintRestAdapters {
	static function main():Void {
		final show = new PluginRouteHandler("probe.Notes", "show", [new PluginHookParameter("id", HookInt)], [
			new PluginHookParameter("id", HookInt),
			new PluginHookParameter("title", HookString),
			new PluginHookParameter("done", HookBool)
		], "src/probe/Notes.hx", 3, 2, 5, 3);
		final status = new PluginRouteHandler("probe.Notes", "status", [], [new PluginHookParameter("ok", HookBool)], "src/probe/Notes.hx", 7, 2, 9, 3);
		final greet = new PluginRouteHandler("probe.Notes", "greet", [new PluginHookParameter("name", HookString)],
			[new PluginHookParameter("message", HookString)], "src/probe/Notes.hx", 11, 2, 13, 3);
		final routes = [
			new PluginRoute("probe/v1", "/notes/(?P<id>\\d+)", ["id"], RouteCapability("edit_posts"), show),
			new PluginRoute("probe/v1", "/status", [], RoutePublic, status),
			new PluginRoute("probe/v1", "/greetings/(?P<name>[^/]+)", ["name"], RoutePublic, greet)
		];
		final source = PhpSourceRange.at("src/probe/Site.hx", 1, 1, 1, 2);
		final methods = [
			PluginRestAdapter.handlerMethod(show, "Private\\Probe\\Notes"),
			PluginRestAdapter.handlerMethod(status, "Private\\Probe\\Notes"),
			PluginRestAdapter.handlerMethod(greet, "Private\\Probe\\Notes"),
			PluginRestAdapter.permissionMethod("edit_posts", source)
		];
		for (route in routes) {
			PluginRestAdapter.registration(route);
		}
		final bridge = new PhpClass(PhpClassKindClass, PhpIdentifier.named("PrivateBridge"), source, null, [], [], methods);
		final file = new PhpFile("includes/PrivateBridge.php", PhpQualifiedName.relative("Acme\\Probe"), true, [PhpClassDeclaration(bridge)]);
		Sys.print(new WordPressPhpPrinter().print(file).source);
	}
}
