package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.Url;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <form action={Url.literal("tel:+15550100")}><button>{title}</button></form>;
	}
}
