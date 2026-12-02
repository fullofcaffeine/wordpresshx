package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	public static function badge(label:String):ServerMarkup {
		return <span>{label}</span>;
	}

	public static function render(label:String):ServerMarkup {
		return <div title={badge(label)}>{label}</div>;
	}
}
