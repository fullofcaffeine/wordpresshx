package cards.markup;

/**
	Stands in for a server render function. The browser compile only checks
	that this module exists; it never types it, so its body may use server
	HXX that the browser profile cannot compile.
**/
final class CardView {
	public static function render(title:String, count:Int, highlighted:Bool):wordpress.hx.hxx.ServerMarkup {
		return <section class="dynamic-card"><h2>{title}</h2></section>;
	}
}
