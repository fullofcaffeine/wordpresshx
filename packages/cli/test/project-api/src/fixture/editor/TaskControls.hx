package fixture.editor;

import wordpress.hx.gutenberg.components.TextControl;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.editor.MetaControl;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** Browser code: controls of a meta panel's fields, which the server compiles see as stubs. */
final class TaskControls {
	public static function due(control:MetaControl<String>):ReactNode {
		return <TextControl __next40pxDefaultSize={true} label={control.label} value={control.value} onChange={control.set} />;
	}

	public static function done(control:MetaControl<Bool>):ReactNode {
		return <ToggleControl checked={control.value} label={control.label} onChange={control.set} />;
	}
}
