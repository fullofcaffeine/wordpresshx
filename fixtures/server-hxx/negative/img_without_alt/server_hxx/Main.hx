package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <figure>
			<img src={Url.literal("/fence.jpg")} aria-label={title}/>
			<figcaption>{title}</figcaption>
		</figure>;
	}
}
