import { registerBlockType } from '@wordpress/blocks';
import { useBlockProps } from '@wordpress/block-editor';
import { Button } from '@wordpress/components';

import metadata from './block.json';

function Edit( { attributes, setAttributes } ) {
	const { count } = attributes;

	return (
		<div { ...useBlockProps() }>
			<p aria-live="polite" aria-atomic="true">
				Latest recipes: { count }
			</p>
			<Button
				variant="secondary"
				onClick={ () => setAttributes( { count: count + 1 } ) }
			>
				Show one more
			</Button>
		</div>
	);
}

// A dynamic block: the post stores only the count, and render.php lists the posts.
registerBlockType( metadata.name, { edit: Edit } );
