<?php

/**
 * Plugin Name: Typed Rest Listener
 *
 * Another plugin, written by hand, that extends the plugin of
 * test-plugin-rest.py through the hooks that its Haxe code fires. The todo ID
 * chooses what a callback answers: 7 answers as the hook asks, and the others
 * make the mistakes that a plugin can make. plugin-rest-wordpress.php includes
 * this file, as WordPress includes the main file of an active plugin.
 */

declare(strict_types=1);

$GLOBALS['typed_rest_heard'] = array();

add_filter(
    'typed_rest_title_text',
    static function ($text, $todo_id) {
        $GLOBALS['typed_rest_heard'][] = array('typed_rest_title_text', $text, $todo_id);
        switch ($todo_id) {
            case 7:
                return '<b>' . $text . '</b> by a listener';
            case 8:
                return array($text);
            case 10:
                throw new RuntimeException('the listener failed');
        }
        // A callback that forgets to return answers null.
    },
    10,
    2
);

add_filter(
    'typed_rest_save_step',
    static function ($step, $todo_id) {
        $GLOBALS['typed_rest_heard'][] = array('typed_rest_save_step', $step, $todo_id);
        return array(7 => '5', 8 => 'many', 9 => 4294967301)[$todo_id];
    },
    10,
    2
);

add_filter(
    'typed_rest_tell_saves',
    static function ($tell, $todo_id) {
        $GLOBALS['typed_rest_heard'][] = array('typed_rest_tell_saves', $tell, $todo_id);
        return array(7 => true, 8 => 1, 9 => false)[$todo_id];
    },
    10,
    2
);

add_action(
    'typed_rest_saves_counted',
    static function ($saves, $todo_id, $many) {
        $GLOBALS['typed_rest_heard'][] = array('typed_rest_saves_counted', $saves, $todo_id, $many);
    },
    10,
    3
);
