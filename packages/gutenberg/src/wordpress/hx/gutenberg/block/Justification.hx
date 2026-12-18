package wordpress.hx.gutenberg.block;

/**
	How a layout places its blocks along its main axis (`supports.layout`'s
	`justifyContent`). The flex layout offers `Left`, `Center`, `Right`, and
	`SpaceBetween` when horizontal or `Stretch` when vertical; the
	constrained layout offers `Left`, `Center` and `Right`.
**/
enum abstract Justification(String) {
	var Left = "left";
	var Center = "center";
	var Right = "right";
	var SpaceBetween = "space-between";
	var Stretch = "stretch";
}
