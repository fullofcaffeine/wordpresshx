package server_hxx;

import wordpress.hx.hxx.ServerMarkup;

/** Loops over a list written in the markup, over an Array<Int> local, and a comprehension over a range. **/
class Main {
	public static function main():Void {}

	public static function render(title:String):ServerMarkup {
		final counts = [1, 2];
		return <ul>
			<for {item in ["<a>", title]}><li class={item}>{item}</li></for>
			<for {count in counts}><li>{count}{[for (index in 0...count) "*"].join("")}</li></for>
		</ul>;
	}
}
