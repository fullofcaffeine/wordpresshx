package shop.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** A sidebar view. */
final class Panel {
	public static function render():ReactNode {
		return <p>Shop panel</p>;
	}

	public static function labelled(label:String):ReactNode {
		return <p>{label}</p>;
	}
}
