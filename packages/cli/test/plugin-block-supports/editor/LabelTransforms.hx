package typed.supports.editor;

/** The functions of the plugin's block transforms. */
final class LabelTransforms {
	/** A list becomes a label of its first label. */
	public static function firstOf(list:LabelList):Label {
		return {label: list.labels.length > 0 ? list.labels[0] : "label"};
	}

	/** Several labels merge into one list, in their order. */
	public static function merge(labels:Array<Label>):LabelList {
		return {labels: [for (label in labels) label.label]};
	}

	/** A panel becomes a frame of its tone; the frame gets the panel's blocks. */
	public static function frameOf(panel:Panel):Frame {
		return {kind: panel.tone};
	}
}
