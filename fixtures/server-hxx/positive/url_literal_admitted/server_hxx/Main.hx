package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

/** URLs that the URL rule admits, as Url.literal values and literal attributes. **/
class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <nav>
			<a href={Url.literal("https://example.test/a?b=c#d")}>{title}</a>
			<a href={Url.literal("/path")}>{title}</a>
			<a href={Url.literal("#top")}>{title}</a>
			<a href={Url.literal("HTTP://EXAMPLE.TEST/A")}>{title}</a>
			<a href={Url.literal("/a?b=1&c=2&amp;d=%20%0b")}>{title}</a>
			<a href={Url.literal("/café/ünïcödé")}>{title}</a>
			<a href={Url.literal("?paged=2")}>{title}</a>
			<a href={Url.literal("index.php?p=3")}>{title}</a>
			<a href={Url.literal("mailto:a@example.test?subject=Hi there")}>{title}</a>
			<a href="/todos?view=all&amp;sort=new#done">{title}</a>
			<a href="tel:+1 555 0100">{title}</a>
		</nav>;
	}
}
