package wordpress.hx.gutenberg.block._internal;

import genes.ts.Unknown;

/**
	One block of a template as WordPress's `template` option of
	`useInnerBlocksProps` takes it: the array `[name, attributes, inner
	blocks]`. `InnerBlocksBuilder` makes each one from a `Template.block`
	entry, after it checked the attributes against the block's attributes
	class and the inner blocks entry by entry.
**/
@:ts.type("ReadonlyArray<unknown>")
abstract TemplateBlock(Array<Unknown>) {
	inline function new(value:Array<Unknown>) {
		this = value;
	}

	static inline function of<Attributes>(name:String, attributes:Attributes, children:Array<TemplateBlock>):TemplateBlock {
		// WordPress's template entry is an array whose three items have three
		// types, and the attributes object has a different type for each block,
		// so the items are marked as Genes' boundary values here. It is safe:
		// only InnerBlocksBuilder calls this (through @:privateAccess), with a
		// literal block name, an attributes object it typed field by field
		// against that block's attributes class, and entries it built the same
		// way; Haxe never reads the items back.
		return new TemplateBlock([
			Unknown.fromBoundary(name),
			Unknown.fromBoundary(attributes),
			Unknown.fromBoundary(children)
		]);
	}
}
