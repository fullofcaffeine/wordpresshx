package negative;

import wordpresshx.WordPress;
import wordpresshx.api.PostDate;

typedef Booking = {
	final day:PostDate;
}

/** A date in a request is a text: the handler says which clock it is on. */
final class RouteBodyPostDate {
	public static final definition = WordPress.plugin({
		routes: [Rest.post("/bookings", UserCan(EditPosts), record)]
	});

	public static function record(body:Booking):NegativeTodo {
		return {id: 1, title: body.day.siteText()};
	}
}
