package task.panel.editor;

import wordpress.hx.gutenberg.components.ButtonProps.ButtonVariant;

/**
	The chore panel's controls of the room and the effort. Each is a component
	that receives its field's `MetaControl`: the value, the function that
	edits it, and the field's label.
**/
final class ChoreControls {
	/**
		The room: a text field with help text, and a button that sets the
		kitchen, with a note of its own state (a hook), which stays while the
		panel renders again and goes when the editor loads again.
	**/
	public static function room(control:MetaControl<String>):BrowserNode {
		final picked = useState(false);
		final note = picked.value ? tr("Set to the kitchen.") : "";
		return <div className="task-panel-room">
			<TextControl __next40pxDefaultSize={true} help={tr("Where the chore is done.")} label={control.label} onChange={control.set} value={control.value} />
			<Button onClick={_ -> {
				picked.set(true);
				control.set("Kitchen");
			}} variant={ButtonVariant.Secondary}>{tr("Kitchen")}</Button>
			<p ariaLive="polite" className="task-panel-room__note">{note}</p>
		</div>;
	}

	/**
		The effort in hours: the number, between buttons that take one hour away
		and add one. `set` writes only an `Int` in 32 bits, so one hour more than
		2147483647 writes nothing.
	**/
	public static function effort(control:MetaControl<Int>):BrowserNode {
		return <div ariaLabel={control.label} className="task-panel-effort" role="group">
			<Button ariaLabel={tr("One hour less")} onClick={_ -> control.set(control.value - 1)} variant={ButtonVariant.Secondary}>-</Button>
			<span ariaAtomic={true} ariaLive="polite" className="task-panel-effort__hours">{Std.string(control.value)}</span>
			<Button ariaLabel={tr("One hour more")} onClick={_ -> control.set(control.value + 1)} variant={ButtonVariant.Secondary}>+</Button>
		</div>;
	}
}
