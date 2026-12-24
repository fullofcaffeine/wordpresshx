package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

class Main {
	public static function main():Void {}

	static inline function box(body:ServerMarkup):ServerMarkup {
		return <div>{body}</div>;
	}

	public static function render(body:ServerMarkup):ServerMarkup {
		return box(body);
	}
}
