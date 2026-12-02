package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <div class="a" class={title}>{title}</div>;
	}
}
