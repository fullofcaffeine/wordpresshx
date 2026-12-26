package recipe.cards.editor;

/**
	The recipe card in the block editor, in the site's language: a list to
	choose the recipe from, and what the card will say about it. Both come from
	the plugin's own REST routes, called by the name of their handler. The
	server draws the front end (`RecipeCard.render`).
**/
final class CardEditor {
	public static function edit(props:EditProps<Card>):BrowserNode {
		final id = props.attributes.recipe;
		final choice = switch Rest.use(Kitchen.recipes) {
			case Loading: <p>{tr("Loading the recipes.")}</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(recipes):
				final options = [for (recipe in recipes) {label: recipe.dish, value: '${recipe.id}'}];
				< SelectControl __next40pxDefaultSize = {
					true
				}
				label = {
					tr("Recipe")
				}
				onChange = {
					next -> EditAttributes.set(props, {recipe: Std.parseInt(next) ?? 0})
				}
				options = {
					[{label: tr("Choose a recipe"), value: "0"}].concat(options)
				}
				value = {
					'$id'
				}
					/ >;
		}
		final facts = switch Rest.use(Kitchen.recipe, id == 0 ? null : {id: id}) {
			case Loading: <p>{id == 0 ? tr("The card shows the recipe that you choose.") : tr("Loading the recipe.")}</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(null): <p>{tr("There is no such recipe any more. Choose another one.")}</p>;
			case Loaded(recipe): <p className="recipe-card-editor__time">{trn(recipe.minutes, 'Ready in ${recipe.minutes} minute', 'Ready in ${recipe.minutes} minutes')}</p>;
		}
		return <div {...BlockProps.edit({className: "recipe-card-editor"})}>
			{choice}
			<div ariaLive="polite">{facts}</div>
		</div>;
	}
}
