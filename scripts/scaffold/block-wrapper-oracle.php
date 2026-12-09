<?php
/**
 * Plugin Name: Block wrapper oracle (test only)
 * Description: Registers oracle/card, a hand-written dynamic block with the supports of typed-cards/card, for the blocks lane to compare wrapper attributes with.
 */

add_action(
	'init',
	static function (): void {
		register_block_type( __DIR__ . '/block-wrapper-oracle' );
	}
);
