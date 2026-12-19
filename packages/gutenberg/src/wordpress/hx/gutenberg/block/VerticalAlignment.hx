package wordpress.hx.gutenberg.block;

/**
	How a flex layout places its blocks across its main axis
	(`supports.layout`'s `verticalAlignment`): `Top`, `Center`, `Bottom`, and
	`Stretch` when horizontal or `SpaceBetween` when vertical.
**/
enum abstract VerticalAlignment(String) {
	var Top = "top";
	var Center = "center";
	var Bottom = "bottom";
	var SpaceBetween = "space-between";
	var Stretch = "stretch";
}
