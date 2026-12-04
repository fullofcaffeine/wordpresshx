<?php
/**
 * Plugin Name:       Recipe Cards
 * Description:       A recipe card block, a grams-to-ounces REST route and a card settings page for a food blog.
 * Version:           0.1.0
 * Requires at least: 7.0
 * Requires PHP:      7.4
 *
 * @package RecipeCards
 */

namespace RecipeCards;

defined( 'ABSPATH' ) || exit;

require_once __DIR__ . '/includes/hooks.php';
require_once __DIR__ . '/includes/rest-api.php';
require_once __DIR__ . '/includes/rest-posts.php';
require_once __DIR__ . '/includes/block.php';
require_once __DIR__ . '/includes/settings.php';
