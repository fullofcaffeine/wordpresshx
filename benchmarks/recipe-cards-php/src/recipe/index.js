import { registerBlockType } from '@wordpress/blocks';
import { useBlockProps } from '@wordpress/block-editor';
import { Button, TextControl, ToggleControl } from '@wordpress/components';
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
			<p aria-live="polite">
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
			<ToggleControl
				label={ __( 'Vegetarian', 'recipe-cards' ) }
				checked={ vegetarian }
				onChange={ ( value ) => setAttributes( { vegetarian: value } ) }
			/>
		</div>
	);
}

// A dynamic block: the post stores only the attributes, and render.php writes the front end.
registerBlockType( metadata.name, { edit: Edit } );
