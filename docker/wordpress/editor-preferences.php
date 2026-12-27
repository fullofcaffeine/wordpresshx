<?php

declare(strict_types=1);

/**
 * Stores a test user's editor preferences, as after a first visit: no welcome guide, and no patterns to choose for a page.
 *
 * WordPress 7.0 asks the server for the preferences of a user who has none while the editor loads, and its answer
 * replaces what a script has set in the browser before: the guide then comes back and covers the editor. So the browser
 * checks set nothing: install.php stores the administrator's preferences, and a check stores those of a user it adds.
 */
function wordpresshx_store_editor_preferences(int $user_id): void
{
    global $wpdb;
    $preferences = array(
        '_modified' => gmdate('c'),
        'core' => array('enableChoosePatternModal' => false),
        'core/edit-post' => array('welcomeGuide' => false),
    );
    update_user_meta($user_id, $wpdb->get_blog_prefix() . 'persisted_preferences', $preferences);
}
