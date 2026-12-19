package wordpress.hx.gutenberg.block;

/**
	The sides of a block whose padding or margin an author may set
	(`supports.spacing`'s `padding` and `margin`): some of `Top`, `Right`,
	`Bottom` and `Left`, or of the axes `Vertical` and `Horizontal`, not both.

	```haxe
	supports: {spacing: {padding: [Top, Bottom], margin: [Vertical]}}
	```
**/
enum abstract SpacingSide(String) {
	var Top = "top";
	var Right = "right";
	var Bottom = "bottom";
	var Left = "left";
	var Vertical = "vertical";
	var Horizontal = "horizontal";
}
