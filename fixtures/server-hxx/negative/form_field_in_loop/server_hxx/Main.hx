package server_hxx;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.hxx._internal.FormTarget;

@:structInit final class Due {
	public final todo:Int;
	public final due:String;
	public final notify:Bool;
}

class Main {
	public static function main():Void {}

	public static function render(id:Int, late:Bool, dates:Array<String>):ServerMarkup {
		return <form action={FormTarget.of("due", Due)}>
			<input type="hidden" name="todo" value={id}/>
			<for {date in dates}><input type="text" name="due" value={date}/></for>
			<input type="checkbox" name="notify" value="1"/>
		</form>;
	}
}
