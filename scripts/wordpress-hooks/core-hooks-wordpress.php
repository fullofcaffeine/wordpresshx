<?php

declare(strict_types=1);

// Run WordPress 7.0's own code paths that fire the core hooks of the typed-core
// test plugin, inside the WordPress container, and print what came back:
//
//   core-hooks-wordpress.php <bridge-class>
//
// wp_insert_post() fires save_post, the_content() and wp_trim_excerpt() apply
// the_content and excerpt_length, comments_open() applies comments_open, and
// get_the_title() applies the_title. The plugin registered a typed Haxe
// callback on each through CoreHooks. Every _doing_it_wrong() report is
// recorded: the generated adapter reports a call whose arguments do not have
// the contract's types, so an empty list means core passed what the
// docblocks say.

if ($argc !== 2) {
    fwrite(STDERR, "usage: core-hooks-wordpress.php <bridge-class>\n");
    exit(2);
}

require '/var/www/html/wp-load.php';

$bridge = $argv[1];
$registration_of = static function (string $hook, string $method) use ($bridge): array {
    global $wp_filter;
    $priority = has_filter($hook, array($bridge, $method));
    return array(
        'priority' => $priority,
        'acceptedArgs' => $priority === false ? null : ($wp_filter[$hook]->callbacks[$priority][$bridge . '::' . $method]['accepted_args'] ?? null),
    );
};
$reports = array();
add_action('doing_it_wrong_run', static function ($function, $message) use (&$reports): void {
    $reports[] = $function . ': ' . $message;
}, 10, 2);

$insert = static function (string $title): int {
    $id = wp_insert_post(
        array(
            'post_title' => $title,
            'post_content' => 'One two three four five six seven eight nine ten eleven twelve',
            'post_status' => 'publish',
            'comment_status' => 'open',
        ),
        true
    );
    if (is_wp_error($id)) {
        fwrite(STDERR, $id->get_error_message() . "\n");
        exit(1);
    }
    return $id;
};

$first = $insert('Core hooks');
$GLOBALS['post'] = get_post($first);
setup_postdata($GLOBALS['post']);
ob_start();
the_content();
$content = (string) ob_get_clean();
$excerpt = wp_trim_excerpt('', $GLOBALS['post']);
$title = get_the_title($first);
$second = $insert('Second post');

echo wp_json_encode(
    array(
        'registrations' => array(
            'the_content' => $registration_of('the_content', 'addFooter'),
            'save_post' => $registration_of('save_post', 'rememberSave'),
            'excerpt_length' => $registration_of('excerpt_length', 'shorterExcerpt'),
            'comments_open' => $registration_of('comments_open', 'closeComments'),
            'the_title' => $registration_of('the_title', 'markTitle'),
        ),
        'first' => $first,
        'second' => $second,
        'content' => $content,
        'excerpt' => $excerpt,
        'title' => $title,
        'firstOpen' => comments_open($first),
        'secondOpen' => comments_open($second),
        'reports' => $reports,
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
