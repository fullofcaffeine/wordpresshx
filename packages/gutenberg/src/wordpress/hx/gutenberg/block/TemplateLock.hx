package wordpress.hx.gutenberg.block;

import haxe.extern.EitherType;

/**
	How much an author may change the blocks inside a block
	(`InnerBlocksProps.edit`'s `templateLock`), as WordPress's
	`templateLock` of `useInnerBlocksProps`:

	- `All`: no block may be inserted, moved or removed, and the blocks
	  always follow the template;
	- `Insert`: no block may be inserted or removed, but blocks may move;
	- `ContentOnly`: only the content of the blocks may change, and the
	  blocks always follow the template;
	- `Unlocked`: writes `false`, which lifts a lock that a block around
	  this one sets. Write `Unlocked`, not `false`.

	Leaving `templateLock` out is not `Unlocked`: the inner blocks then
	inherit the lock of the block around this one, as WordPress does.
**/
@:ts.type("'all' | 'insert' | 'contentOnly' | false")
enum abstract TemplateLock(EitherType<String, Bool>) {
	var All = "all";
	var Insert = "insert";
	var ContentOnly = "contentOnly";
	var Unlocked = false;
}
