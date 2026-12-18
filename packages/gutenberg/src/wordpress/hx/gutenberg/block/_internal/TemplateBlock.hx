package wordpress.hx.gutenberg.block._internal;

import genes.ts.Unknown;

/**
	One block of a template as WordPress's `template` option of
	`useInnerBlocksProps` takes it: `[name, attributes]`, or `[name,
	attributes, inner blocks]` when the entry gives inner blocks.
	`InnerBlocksBuilder` makes each one from a `Template.block` entry, after it
	checked the attributes against the block's attributes class and the inner
	blocks entry by entry.

	The two forms differ in WordPress: where a template applies again (a lock
	of `all` or `contentOnly`, `synchronizeBlocksWithTemplate` in
	`@wordpress/blocks`), an entry without inner blocks keeps the blocks that
	the block holds, and an entry with an empty list removes them.
**/
@:ts.type("ReadonlyArray<unknown>")
abstract TemplateBlock(Array<Unknown>) {
	inline function new(value:Array<Unknown>) {
		this = value;
	}

	/*
		WordPress's template entry is an array whose items have different
		types, and the attributes object has a different type for each block,
		so the items are marked as Genes' boundary values here. It is safe:
		only InnerBlocksBuilder calls these (through @:privateAccess), with a
		literal block name, an attributes object it typed field by field
		against that block's attributes class, and entries it built the same
		way; Haxe never reads the items back.
	 */
	static inline function of<Attributes>(name:String, attributes:Attributes):TemplateBlock {
		return new TemplateBlock([Unknown.fromBoundary(name), Unknown.fromBoundary(attributes)]);
	}

	static inline function holding<Attributes>(name:String, attributes:Attributes, children:Array<TemplateBlock>):TemplateBlock {
		return new TemplateBlock([
			Unknown.fromBoundary(name),
			Unknown.fromBoundary(attributes),
			Unknown.fromBoundary(children)
		]);
	}
}
