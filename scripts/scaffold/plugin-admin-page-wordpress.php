<?php

declare(strict_types=1);

// Test-only helper for the admin page lane, run with PHP inside the WordPress
// container:
//
//   setup       create an editor and an author, and one task of the author
//               and one of the administrator; print the two IDs
//   task <id>   print the task's stored due date and notify value
//   reset <id>  give the task the due date 2026-01-01 and no notify value

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

/** @return int The new user's or post's ID; the script stops on an error. */
function wphx_id($id): int
{
    if (is_wp_error($id) || 0 === $id) {
        fwrite(STDERR, is_wp_error($id) ? $id->get_error_message() . "\n" : "nothing was created\n");
        exit(1);
    }
    return $id;
}

$command = $argv[1] ?? '';
if ('setup' === $command) {
    $users = array();
    foreach (array('editor', 'author') as $role) {
        $users[$role] = wphx_id(wp_insert_user(array(
            'user_login' => 'wordpresshx_' . $role,
            'user_pass' => 'wordpresshx-test-only',
            'user_email' => $role . '@example.invalid',
            'role' => $role,
        )));
    }
    // A title with markup, as an administrator with unfiltered_html can store it.
    kses_remove_filters();
    $tasks = array();
    foreach (array('hostile' => array('A <script>alert(1)</script> & "roof"', 1), 'own' => array('Paint the fence', $users['author'])) as $name => $task) {
        $tasks[$name] = wphx_id(wp_insert_post(array(
            'post_type' => 'task_board_task',
            'post_status' => 'publish',
            'post_title' => $task[0],
            'post_author' => $task[1],
            'meta_input' => array('_task_board_due' => '2026-01-01'),
        ), true));
    }
    echo wp_json_encode($tasks), "\n";
    exit(0);
}
if ('task' === $command) {
    echo wp_json_encode(array(
        'due' => get_post_meta((int) $argv[2], '_task_board_due', true),
        'notify' => get_post_meta((int) $argv[2], '_task_board_notify', true),
    )), "\n";
    exit(0);
}
if ('reset' === $command) {
    update_post_meta((int) $argv[2], '_task_board_due', '2026-01-01');
    delete_post_meta((int) $argv[2], '_task_board_notify');
    echo "true\n";
    exit(0);
}
fwrite(STDERR, "usage: plugin-admin-page-wordpress.php setup | task <id> | reset <id>\n");
exit(2);
