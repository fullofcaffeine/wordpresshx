package wordpress.hx.gutenberg.rest;

import haxe.Json;
import js.html.AbortController;
import js.html.AbortSignal;
import wordpress.hx.gutenberg.react.Hooks.useState;

/** `request` of packages/cli/assets/rest-editor.js. wphx writes it beside this module, with the routes of the plugin. */
@:jsRequire("./rest-client.js", "request")
private extern function request<Params, Answer>(route:String, params:Params, ?signal:AbortSignal):RestAnswer<Answer>;

/**
	`useEffect` with a cleanup. Genes has one in `genes.react`, but its hooks
	are only for functions marked `@:genes.reactComponent`, and a block's
	views are not: they have WordPress's names and result.
**/
@:jsRequire("@wordpress/element", "useEffect")
private extern function useEffect(effect:Void->(Void->Void), dependencies:Array<String>):Void;

/** A state with the request that it belongs to. */
private typedef Answered<Answer> = {
	final request:String;
	final state:RestState<Answer>;
}

/**
	The run-time half of `wordpresshx.WordPress.Rest.call` and `Rest.use`,
	whose macro gives the route's name and the types.
**/
class RouteCalls {
	public static function call<Params, Answer>(route:String, params:Params):RestAnswer<Answer> {
		return request(route, params);
	}

	/**
		A React hook: request again only when a value changes. The state is
		kept with its request, so an answer never shows for other values, not
		even in the render between a change and its effect. Null in place of
		the values sends nothing.
	**/
	public static function use<Params, Answer>(route:String, params:Null<Params>):RestState<Answer> {
		final key = params == null ? "" : route + Json.stringify(params);
		final none:Answered<Answer> = {request: "", state: Loading};
		final last = useState(none);
		useEffect(() -> {
			if (last.value.request != "") {
				// So that an old answer does not show when its values come back.
				last.set(none);
			}
			if (params == null) {
				return () -> {};
			}
			final controller = new AbortController();
			final settle = (state:RestState<Answer>) -> {
				// A request that was given up still settles.
				if (!controller.signal.aborted) {
					last.set({request: key, state: state});
				}
			};
			final answer:RestAnswer<Answer> = request(route, params, controller.signal);
			answer.then(value -> settle(Loaded(value)), error -> settle(Failed(error)));
			return () -> controller.abort();
		}, [key]);
		return last.value.request == key ? last.value.state : Loading;
	}
}
