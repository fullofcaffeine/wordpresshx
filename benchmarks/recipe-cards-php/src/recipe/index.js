import { registerBlockType } from '@wordpress/blocks';
import { useBlockProps } from '@wordpress/block-editor';
import { Button, TextControl } from '@wordpress/components';
import { __, _n, sprintf } from '@wordpress/i18n';

import metadata from './block.json';

function Edit( { attributes, setAttributes } ) {
	const { dish, minutes, vegetarian } = attributes;

	return (
		<div { ...useBlockProps() }>
			<TextControl
				__next40pxDefaultSize
				__nextHasNoMarginBottom
				label={ __( 'Dish', 'recipe-cards' ) }
				value={ dish }
				onChange={ ( value ) => setAttributes( { dish: value } ) }
			/>
			<p>
				{ sprintf(
					/* translators: %1$d: the cooking time in minutes */
					_n( 'Ready in %1$d minute', 'Ready in %1$d minutes', minutes, 'recipe-cards' ),
					minutes
				) }
			</p>
			<Button
				variant="secondary"
				onClick={ () => setAttributes( { minutes: minutes + 5 } ) }
			>
				{ __( 'Add 5 minutes', 'recipe-cards' ) }
			</Button>
			<Button
				variant="secondary"
				isPressed={ vegetarian }
				onClick={ () => setAttributes( { vegetarian: ! vegetarian } ) }
			>
				{ vegetarian
					? __( 'Vegetarian: yes', 'recipe-cards' )
					: __( 'Vegetarian: no', 'recipe-cards' ) }
			</Button>
		</div>
	);
}

// A dynamic block: the post stores only the attributes, and render.php writes the front end.
registerBlockType( metadata.name, { edit: Edit } );
