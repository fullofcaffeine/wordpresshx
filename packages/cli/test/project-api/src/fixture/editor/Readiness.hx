package fixture.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** Browser code: a sidebar view, which the server compiles see as a stub. */
final class Readiness {
	public static function render():ReactNode {
		return <p>Ready</p>;
	}

	public static function compact():ReactNode {
		return <p>Compact</p>;
	}
}
