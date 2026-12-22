package server_hxx;

import wordpress.hx.hxx.FormAction;
import wordpress.hx.hxx.ServerMarkup;

@:structInit final class Due {
	public final todo:Int;
	public final due:String;
	public final notify:Bool;
}

class Main {
	public static function main():Void {}

	static function wrap<T>(action:FormAction<T>):ServerMarkup {
		return <form action={action}><button>Go</button></form>;
	}

	public static function render(id:Int, late:Bool, dates:Array<String>):ServerMarkup {
		return <p>{id}</p>;
	}
}
