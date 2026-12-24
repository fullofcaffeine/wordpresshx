package wordpress.hx.gutenberg.block;

/**
 * Values WordPress supplies while a block is being edited.
 *
 * Attribute writes go through `EditAttributes.set`, which checks each field
 * and value before emitting WordPress' native partial update.
 */
@:ts.type("{ readonly name: string; readonly attributes: $0; readonly clientId: string; readonly isSelected: boolean; readonly className?: string; readonly setAttributes: (next: Partial<$0>) => void }")
extern class EditProps<Attributes> {
	/** The block's registered name, such as `typed-cards/card`, which the block editor passes to every edit view. */
	public final name:String;

	public final attributes:Attributes;
	public final clientId:String;
	public final isSelected:Bool;
	public final className:Null<String>;

	private function setAttributes<Update:{}>(update:Update):Void;
}
