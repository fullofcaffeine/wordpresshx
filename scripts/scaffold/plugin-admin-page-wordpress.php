<?php

declare(strict_types=1);

// Test-only helper for the admin page lane, run with PHP inside the WordPress
// container:
//
//   setup       create an editor, an author and a reviewer, and the tasks
//               and other posts below, and give the editor and the
//               administrator the plugin's own capabilities; print the IDs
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
    // Someone who may open the task review, because of edit_others_posts, but who
    // has neither edit_published_posts nor manage_options: only drafts are theirs to edit.
    $users['reviewer'] = wphx_id(wp_insert_user(array(
        'user_login' => 'wordpresshx_reviewer',
        'user_pass' => 'wordpresshx-test-only',
        'user_email' => 'reviewer@example.invalid',
        'role' => 'contributor',
    )));
    get_user_by('id', $users['reviewer'])->add_cap('edit_others_posts');
    // What the plugin asks for with Capability.custom. No role has these until something grants them.
    foreach (array('view_totals', 'count_tasks', 'read_reminders', 'estimate_tasks') as $capability) {
        get_user_by('id', $users['editor'])->add_cap($capability);
    }
    get_user_by('id', 1)->add_cap('clear_dates');
    // A title with markup, as an administrator with unfiltered_html can store it.
    kses_remove_filters();
    $tasks = array();
    foreach (array(
        'hostile' => array('A <script>alert(1)</script> & "roof"', 1),
        'own' => array('Paint the fence', $users['author']),
        'draft' => array('Mow the lawn', $users['reviewer'], 'draft'),
        // The other statuses that a PostOf field takes, and one that another plugin added.
        'pending' => array('Pending', 1, 'pending'),
        'private' => array('Private', 1, 'private'),
        'scheduled' => array('Scheduled', 1, 'future'),
        'archived' => array('Archived', 1, 'archived'),
        // A post of WordPress's own type with the task's meta, and two tasks that are gone.
        'post' => array('Not a task', $users['author'], 'publish', 'post'),
        'trashed' => array('Thrown away', $users['author']),
        'deleted' => array('Deleted', $users['author']),
    ) as $name => $task) {
        $tasks[$name] = wphx_id(wp_insert_post(array(
            'post_type' => $task[3] ?? 'task_board_task',
            'post_status' => $task[2] ?? 'publish',
            'post_date' => 'future' === ($task[2] ?? '') ? '2099-01-01 00:00:00' : '',
            'post_title' => $task[0],
            'post_author' => $task[1],
            'meta_input' => array('_task_board_due' => '2026-01-01'),
        ), true));
    }
    if (!wp_trash_post($tasks['trashed']) || !wp_delete_post($tasks['deleted'], true)) {
        fwrite(STDERR, "a task was not removed\n");
        exit(1);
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
