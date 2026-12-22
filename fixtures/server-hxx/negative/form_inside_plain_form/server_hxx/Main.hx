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
		return <form action="/search">
			<if {late}>
				<form action={FormTarget.of("due", Due)}>
					<input type="hidden" name="todo" value={id}/>
					<input type="text" name="due"/>
					<input type="checkbox" name="notify" value="1"/>
				</form>
			</if>
		</form>;
	}
}
