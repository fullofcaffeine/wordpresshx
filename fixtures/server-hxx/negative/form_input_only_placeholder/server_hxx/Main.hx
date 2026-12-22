package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <form action={Url.literal("/search")}>
			<input type="search" name="s" placeholder={title} aria-label=""/>
		</form>;
	}
}
