<?php

declare(strict_types=1);

// Test-only must-use plugin of the blocks lane's WordPress site. It registers
// a widget area, which opens Appearance > Widgets (the block widgets editor)
// with the pinned image's block theme, and records every _doing_it_wrong()
// call of every request in the option wordpresshx_doing_it_wrong, which
// plugin-blocks-wordpress.php prints. WordPress fires doing_it_wrong_run
// whether or not WP_DEBUG is on.

// The single-block requests exercise the real German script catalog.
// Leave the editor, REST, and other public requests in their usual locale.
if (isset($_GET['wphx_view_de'])) {
    add_filter('determine_locale', static fn (): string => 'de_DE');
}

add_action(
    'widgets_init',
    static function (): void {
        register_sidebar(
            array(
                'id' => 'wordpresshx-probe',
                'name' => 'WordPressHx probe',
            )
        );
    }
);

add_action(
    'doing_it_wrong_run',
    static function (string $function_name, string $message): void {
        $calls = get_option('wordpresshx_doing_it_wrong', array());
        $calls = is_array($calls) ? $calls : array();
        $calls[] = array(
            'function' => $function_name,
            'message' => $message,
            'request' => isset($_SERVER['REQUEST_URI']) ? (string) $_SERVER['REQUEST_URI'] : '',
        );
        update_option('wordpresshx_doing_it_wrong', $calls, false);
    },
    10,
    2
);
