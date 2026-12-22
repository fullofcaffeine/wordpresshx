<?php

// Test-only must-use plugin: gives any logged-in user a valid nonce of their
// own for the action in ?wphx_nonce, so that the admin page lane can show that
// the capability check refuses a user whose nonce is right.

declare(strict_types=1);

add_action(
    'admin_init',
    static function (): void {
        if (isset($_GET['wphx_nonce'])) {
            echo 'nonce:' . wp_create_nonce((string) $_GET['wphx_nonce']);
            exit;
        }
    }
);
