package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

typedef Row = {
	final title:String;
	final note:Null<String>;
}

class Main {
	public static function main():Void {}

	/** Server HXX loops over any array of records; reflaxe.php refuses a record field that can be null. */
	public static function render(rows:Array<Row>):ServerMarkup {
		return <ul><for {row in rows}><li>{row.title}</li></for></ul>;
	}
}
