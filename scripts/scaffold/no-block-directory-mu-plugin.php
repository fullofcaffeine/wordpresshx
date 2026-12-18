<?php

declare(strict_types=1);

// test-plugin-inner-blocks.py runs the block editor without WordPress.org's
// block directory. When no installed block matches an inserter search, the
// directory's panel searches WordPress.org for blocks to install, so what the
// search shows would depend on the network. Without it, the inserter says
// "No results found." (InserterNoResults in @wordpress/block-editor).
// WordPress adds the directory's script in wp-includes/default-filters.php,
// which runs before must-use plugins load.
remove_action('enqueue_block_editor_assets', 'wp_enqueue_editor_block_directory_assets');
