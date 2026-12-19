package wordpress.hx.gutenberg.block;

/**
	Where the editor offers a block variation (`scope` of a variation in
	`block.json`): `Inserter`, the inserter's list of blocks; `Block`, the
	variation picker that a block's placeholder shows; and `Transform`, the
	block's toolbar switcher and the inspector's variation control. A
	variation without `scope` has `Inserter` and `Block`.

	```haxe
	variations: [{name: "quiet", title: "Quiet deck", attributes: {tone: "quiet"}, scope: [Transform]}]
	```
**/
enum abstract VariationScope(String) {
	var Inserter = "inserter";
	var Block = "block";
	var Transform = "transform";
}
