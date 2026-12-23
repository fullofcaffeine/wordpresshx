<?php

declare(strict_types=1);

spl_autoload_register( static function (string $class_name): void {
	$class_files = array(
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_10_SiteFooter' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/10_SiteFooter/10_SiteFooter.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_10_SiteHeader' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/10_SiteHeader/10_SiteHeader.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_11_MissingView' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/11_MissingView/11_MissingView.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_7_Article' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/7_Article/7_Article.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_8_PageView' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/8_PageView/8_PageView.php',
		'Quiet\\Press_Theme\\Markup\\ReflaxePhpInt32Runtime' => __DIR__ . '/markup/runtime/ReflaxePhpInt32Runtime.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_7_Reading' => __DIR__ . '/markup/modules/5_quiet/5_press/7_Reading/7_Reading.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_9_Summaries' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/9_Summaries/9_Summaries.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_10_SearchView' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/10_SearchView/10_SearchView.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_11_ArchiveView' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/11_ArchiveView/11_ArchiveView.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_7_Listing' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/7_Listing/7_Listing.php',
		'Quiet\\Press_Theme\\Markup\\Hx_5_quiet_5_press_6_markup_9_FrontView' => __DIR__ . '/markup/modules/5_quiet/5_press/6_markup/9_FrontView/9_FrontView.php',
		'Quiet\\Press_Theme\\TemplateLocals' => __DIR__ . '/TemplateLocals.php',
	);
	if ( isset( $class_files[ $class_name ] ) ) {
		require_once $class_files[ $class_name ];
	}
} );
