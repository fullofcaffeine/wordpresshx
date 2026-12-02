package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		return <div><switch {title}><case {""}><p>Untitled</p><case {_}><p>{title}</p></switch></div>;
	}
}
