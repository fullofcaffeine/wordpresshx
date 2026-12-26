package recipe.cards.editor;

/**
	The recipe card in the block editor, in the site's language: a list to
	choose the recipe from, what the card will say about it, and a way to correct
	its cooking time. All three use the plugin's own REST routes, called by the
	name of their handler. The server draws the front end (`RecipeCard.render`).
**/
final class CardEditor {
	public static function edit(props:EditProps<Card>):BrowserNode {
		final id = props.attributes.recipe;
		final corrected = useState((null : Null<Corrected>));
		final choice = switch Rest.use(Kitchen.recipes) {
			case Loading: <p>{tr("Loading the recipes.")}</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(recipes):
				final options = [for (recipe in recipes) {label: recipe.dish, value: '${recipe.id}'}];
				<SelectControl
					__next40pxDefaultSize={true}
					label={tr("Recipe")}
					onChange={next -> EditAttributes.set(props, {recipe: Std.parseInt(next) ?? 0})}
					options={[{label: tr("Choose a recipe"), value: "0"}].concat(options)}
					value={'$id'}
				></SelectControl>;
		}
		final chosen = Rest.use(Kitchen.recipe, id == 0 ? null : {id: id});
		final facts = switch chosen {
			case Loading: <p>{id == 0 ? tr("The card shows the recipe that you choose.") : tr("Loading the recipe.")}</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(null): <p>{tr("There is no such recipe any more. Choose another one.")}</p>;
			case Loaded(recipe):
				// A correction is newer than the answer it was made on, and older than the next one.
				final latest = corrected.value;
				final minutes = latest != null && latest.answer == recipe ? latest.minutes : recipe.minutes;
				<p className="recipe-card-editor__time">{trn(minutes, 'Ready in $minutes minute', 'Ready in $minutes minutes')}</p>;
		}
		final correction = switch chosen {
			case Loaded(recipe) if (recipe != null): <CardEditor.Correction recipe={recipe} onSaved={minutes -> corrected.set({answer: recipe, minutes: minutes})}></CardEditor.Correction>;
			case _: null;
		}
		return <div {...BlockProps.edit({className: "recipe-card-editor"})}>
			{choice}
			<div ariaLive="polite">{facts}</div>
			{correction}
		</div>;
	}

	/** Corrects the cooking time in the recipe itself, so every card and list of it shows the new one. */
	static function Correction(props:CorrectionProps):BrowserNode {
		final typed = useState('${props.recipe.minutes}');
		final saving = useState(false);
		final problem = useState("");
		final save = () -> {
			saving.set(true);
			problem.set("");
			Rest.call(Kitchen.correct, {id: props.recipe.id, minutes: Std.parseInt(typed.value)}).then(answer -> {
				saving.set(false);
				if (answer == null) {
					problem.set(tr("The recipe was not changed. You need the right to edit it."));
				} else {
					typed.set('${answer.minutes}');
					props.onSaved(answer.minutes);
				}
			}, error -> {
				saving.set(false);
				problem.set(error.message);
			});
		};
		return <div className="recipe-card-editor__correction">
			<TextControl
				__next40pxDefaultSize={true}
				label={tr("Cooking time in minutes")}
				min={1}
				onChange={minutes -> typed.set(minutes)}
				type={Number}
				value={typed.value}
			/>
			<p><Button accessibleWhenDisabled={true} disabled={saving.value} onClick={_ -> save()} variant={Secondary}>{tr("Save in the recipe")}</Button></p>
			<if {problem.value != ""}><Notice isDismissible={false} status={Error}>{problem.value}</Notice></if>
		</div>;
	}
}

typedef CorrectionProps = {
	final recipe:RecipeFacts<String>;
	final onSaved:(minutes:Int) -> Void;
}

/** The new cooking time, with the answer of the route that it corrects. */
typedef Corrected = {
	final answer:RecipeFacts<String>;
	final minutes:Int;
}
