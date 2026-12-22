package recipes;

/** How hot a recipe is. */
enum Heat {
	Mild;
	Hot(level:Int);
}
