package wordpresshx.cli.project;

/** One native `GET` register_rest_route registration, in declared order. */
class PluginRoute {
	public final namespace:String;
	public final path:String;

	/** The named groups of `path`, in pattern order; each is one handler parameter. */
	public final groups:Array<String>;

	public final permission:PluginRoutePermission;
	public final handler:PluginRouteHandler;

	public function new(namespace:String, path:String, groups:Array<String>, permission:PluginRoutePermission, handler:PluginRouteHandler) {
		this.namespace = namespace;
		this.path = path;
		this.groups = groups.copy();
		this.permission = permission;
		this.handler = handler;
	}

	/** The handler parameter for one named group. */
	public function parameter(group:String):PluginHookParameter {
		for (parameter in handler.parameters) {
			if (parameter.name == group) {
				return parameter;
			}
		}
		throw new wordpresshx.cli.CliFailure("WPHX5200", "REST route group " + group + " has no handler parameter", 6, "private-php-emission");
	}
}
