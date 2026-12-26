package recipe.cards.editor;

/**
	The ingredient block. It is a static block: WordPress stores the paragraph
	of `save` in the post, where it stays when the plugin is gone.
**/
final class IngredientViews {
	public static function edit(props:EditProps<Ingredient>):BrowserNode {
		final ingredient = props.attributes;
		return <div {...BlockProps.edit({className: "recipe-ingredient-editor"})}>
			<TextControl
				__next40pxDefaultSize={true}
				label={tr("Ingredient")}
				onChange={name -> EditAttributes.set(props, {name: name})}
				value={ingredient.name}
			/>
			<TextControl
				__next40pxDefaultSize={true}
				help={tr("0 when it has no weight, such as salt.")}
				label={tr("Weight in grams")}
				min={0}
				onChange={grams -> EditAttributes.set(props, {grams: Std.parseInt(grams) ?? 0})}
				type={Number}
				value={'${ingredient.grams}'}
			/>
			<p>{Units.line(ingredient)}</p>
		</div>;
	}

	public static function save(props:SaveProps<Ingredient>):BrowserNode {
		return <p {...BlockProps.save({})}>{Units.line(props.attributes)}</p>;
	}
}
