package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

enum abstract State(String) {
	final Open = "open";
	final Done = "done";
}

typedef Row = {
	final title:String;
	final state:State;
}

class Main {
	public static function main():Void {}

	/** An enum value is not text: write it with an inline toString, or compare it in an <if>. */
	public static function render(rows:Array<Row>):ServerMarkup {
		return <ul><for {row in rows}><li>{row.state}</li></for></ul>;
	}
}
