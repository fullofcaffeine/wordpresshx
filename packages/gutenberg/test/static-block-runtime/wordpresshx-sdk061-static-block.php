<?php

declare(strict_types=1);

/**
 * Plugin Name: WordPressHx SDK-061 Static Block Oracle
 * Description: Test-only native consumer for the generated static block artifact.
 * Version: 1.0.0
 * Requires at least: 7.0
 * Requires PHP: 7.4
 */

add_action(
    'init',
    static function (): void {
        $registered = register_block_type(__DIR__ . '/blocks/callout');
        if ($registered === false) {
            throw new RuntimeException('Unable to register the SDK-061 static block artifact.');
        }

        // The blocks with enum attributes: each emitted block.json, with the one script that registers all of their views
        // in place of a bundle beside each block.json.
        $enum_root = __DIR__ . '/enum-attributes';
        $asset = require $enum_root . '/build/editor.asset.php';
        wp_register_script(
            'wordpresshx-enum-attributes',
            plugins_url('enum-attributes/build/editor.js', __FILE__),
            $asset['dependencies'],
            $asset['version'],
            true
        );
        add_filter(
            'block_type_metadata',
            static function (array $metadata) use ($enum_root): array {
                if (strpos($metadata['file'] ?? '', wp_normalize_path($enum_root)) === 0) {
                    $metadata['editorScript'] = 'wordpresshx-enum-attributes';
                }
                return $metadata;
            }
        );
        foreach (array('panel', 'badge', 'tray') as $slug) {
            if (register_block_type($enum_root . '/blocks/' . $slug) === false) {
                throw new RuntimeException('Unable to register the enum attribute block ' . $slug . '.');
            }
        }
    }
);
