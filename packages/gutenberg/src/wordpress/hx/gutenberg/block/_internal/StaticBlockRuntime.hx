package wordpress.hx.gutenberg.block._internal;

import genes.ts.Unknown;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

private typedef NativeStaticBlockSettings<Attributes> = {
	final edit:EditProps<Attributes>->BrowserNode;
	final save:SaveProps<Attributes>->BrowserNode;
	final deprecated:Array<{}>;
}

/** The settings of a static block with transforms: `transforms.from` and `transforms.to` of `registerBlockType`. */
private typedef NativeTransformingBlockSettings<Attributes> = {
	final edit:EditProps<Attributes>->BrowserNode;
	final save:SaveProps<Attributes>->BrowserNode;
	final deprecated:Array<{}>;
	final transforms:{final from:Array<{}>; final to:Array<{}>;};
}

private extern class NativeRegisteredBlock {}

/**
	A block object of the editor, as `createBlock` makes it and as a transform
	receives a block's inner blocks. WordPressHx only passes it on, so it is
	opaque here, and an `object` in the emitted TypeScript.
**/
@:ts.type("object")
private abstract NativeBlock(Unknown) {}

@:jsRequire("@wordpress/blocks", "registerBlockType")
private extern function registerBlockType<Attributes>(name:String, settings:NativeStaticBlockSettings<Attributes>):Null<NativeRegisteredBlock>;

@:jsRequire("@wordpress/blocks", "registerBlockType")
private extern function registerTransformingBlockType<Attributes>(name:String,
	settings:NativeTransformingBlockSettings<Attributes>):Null<NativeRegisteredBlock>;

@:jsRequire("@wordpress/blocks", "createBlock")
private extern function createBlock<Attributes>(name:String, attributes:Attributes, innerBlocks:Array<NativeBlock>):NativeBlock;

/**
	A `block` transform of `registerBlockType`'s `transforms`. `blocks` names
	the other block: in `from`, the block that becomes this one; in `to`, the
	block that this one becomes. `transform` makes the new block from the
	attributes and inner blocks of the block it replaces; with
	`isMultiBlock`, from those of every selected block (switchToBlockType in
	`@wordpress/blocks` 15.13.0).
**/
private typedef NativeBlockTransform<Source> = {
	final type:String;
	final blocks:Array<String>;
	final transform:(attributes:Source, innerBlocks:Array<NativeBlock>) -> NativeBlock;
}

private typedef NativeMultiBlockTransform<Source> = {
	final type:String;
	final blocks:Array<String>;
	final isMultiBlock:Bool;
	final transform:(attributes:Array<Source>, innerBlocks:Array<Array<NativeBlock>>) -> NativeBlock;
}

/**
	Narrow native registration boundary fed only by `StaticBlockBuilder`.
	`register` and `registerTransforming` are private: the builder's code
	reaches them with `@:privateAccess`, after it has checked the save views
	(`SaveEffects`), so other code cannot register a save view unchecked.
**/
class StaticBlockRuntime {
	static inline function register<Attributes>(name:String, edit:EditProps<Attributes>->BrowserNode, save:SaveProps<Attributes>->BrowserNode,
			deprecations:Array<{}>):Void {
		registerBlockType(name, {edit: edit, save: save, deprecated: deprecations});
	}

	/** A static block with transforms, whose entries `blockTransform` and `multiBlockTransform` make. */
	static inline function registerTransforming<Attributes>(name:String, edit:EditProps<Attributes>->BrowserNode, save:SaveProps<Attributes>->BrowserNode,
			deprecations:Array<{}>, from:Array<{}>, to:Array<{}>):Void {
		registerTransformingBlockType(name, {
			edit: edit,
			save: save,
			deprecated: deprecations,
			transforms: {from: from, to: to}
		});
	}

	/**
		A transform that `blocks` lists under the name `named`: the source of
		a `from` transform, the target of a `to` transform. It makes the block
		`target`, whose attributes `map` makes from the source's; the target
		gets the source's inner blocks.
	**/
	public static function blockTransform<Source, Target>(named:String, target:String, map:Source->Target):{} {
		final transform:NativeBlockTransform<Source> = {
			type: "block",
			blocks: [named],
			transform: (attributes, innerBlocks) -> createBlock(target, map(attributes), innerBlocks)
		};
		return transform;
	}

	/**
		As `blockTransform`, for one or more selected blocks, which become one
		block `target`, whose attributes `map` makes from all of theirs; the
		target gets their inner blocks, in order.
	**/
	public static function multiBlockTransform<Source, Target>(named:String, target:String, map:Array<Source>->Target):{} {
		final transform:NativeMultiBlockTransform<Source> = {
			type: "block",
			blocks: [named],
			isMultiBlock: true,
			transform: (attributes, innerBlocks) -> createBlock(target, map(attributes), [for (blocks in innerBlocks) for (block in blocks) block])
		};
		return transform;
	}
}
