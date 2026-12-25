package recipe.desk.editor;

final class RecipeLinkViews {
	public static function edit(props:EditProps<RecipeLink>):BrowserNode {
		final id = props.attributes.id;
		final title = useState("");
		final outcome = useState("");
		final asked = useState((null : Null<{id:Int, lang:String}>));
		final recipe = switch Rest.use(Recipes.find, id == 0 ? null : {id: id}) {
			case Loading: <p className="recipe">Loading</p>;
			case Failed(error): <p className="recipe">{'Failed: ${error.message}'}</p>;
			case Loaded(null): <p className="recipe">No such recipe</p>;
			case Loaded(recipe): <p className="recipe">{'${recipe.id}: ${recipe.title}'}</p>;
		};
		// The values as a record in state, which the view may change field by field; its field `lang` is optional for the route.
		final other = switch Rest.use(Recipes.find, asked.value) {
			case Loading: "loading";
			case Failed(error): error.message;
			case Loaded(null): "none";
			case Loaded(recipe): recipe.title;
		};
		final rename = () -> {
			outcome.set("Saving");
			Rest.call(Recipes.rename, {id: id, title: title.value})
				.then(saved -> outcome.set('Saved ${saved.title}'), error -> outcome.set('Failed: ${error.message}'));
		};
		final open = () -> {
			Rest.call(Recipes.secret).then(note -> outcome.set(note.text), error -> outcome.set('${error.kind} ${error.status ?? 0} ${error.code ?? ""}'));
		};
		final read = () -> {
			Rest.call(Recipes.note, {name: title.value}).then(note -> note.text, error -> '${error.kind}: ${error.message}').then(text -> outcome.set(text));
		};
		return <div {...BlockProps.edit({})}>
			<TextControl __next40pxDefaultSize={true} label="Post" onChange={text -> EditAttributes.set(props, {id: Std.parseInt(text) ?? 0})} type={Number} value={Std.string(id)} />
			{recipe}
			<TextControl __next40pxDefaultSize={true} label="Title" onChange={text -> title.set(text)} value={title.value} />
			<Button onClick={_ -> asked.set({id: id, lang: "de"})}>Ask again</Button>
			<p className="other">{other}</p>
			<Button onClick={_ -> rename()}>Rename</Button>
			<Button onClick={_ -> open()}>Open the safe</Button>
			<Button onClick={_ -> read()}>Read the note</Button>
			<p className="outcome">{outcome.value}</p>
		</div>;
	}

	/** For the public pages. It is in one class with calls that only the editor may make. */
	public static function start():Void {
		js.Browser.document.documentElement?.setAttribute("data-recipe-desk", "started");
	}

	public static function save(props:SaveProps<RecipeLink>):BrowserNode {
		return <p {...BlockProps.save({})}>{'Recipe ${props.attributes.id}'}</p>;
	}
}
