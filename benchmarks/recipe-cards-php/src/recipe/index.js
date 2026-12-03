import { registerBlockType } from '@wordpress/blocks';
import { useBlockProps } from '@wordpress/block-editor';
import { Button, TextControl } from '@wordpress/components';

import metadata from './block.json';

function Edit( { attributes, setAttributes } ) {
	const { dish, minutes, vegetarian } = attributes;

	return (
		<div { ...useBlockProps() }>
			<TextControl
				__next40pxDefaultSize
				__nextHasNoMarginBottom
				label="Dish"
				value={ dish }
				onChange={ ( value ) => setAttributes( { dish: value } ) }
			/>
			<p>Ready in { minutes } minutes</p>
			<Button
				variant="secondary"
				onClick={ () => setAttributes( { minutes: minutes + 5 } ) }
			>
				Add 5 minutes
			</Button>
			<Button
				variant="secondary"
				isPressed={ vegetarian }
				onClick={ () => setAttributes( { vegetarian: ! vegetarian } ) }
			>
				{ vegetarian ? 'Vegetarian: yes' : 'Vegetarian: no' }
			</Button>
		</div>
	);
}

// A dynamic block: the post stores only the attributes, and render.php writes the front end.
registerBlockType( metadata.name, { edit: Edit } );
