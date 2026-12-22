<footer class="site-footer">
<?php
wp_nav_menu(
	array(
		'theme_location'       => 'footer-menu',
		'container'            => 'nav',
		'container_aria_label' => __( 'Footer menu', 'quiet-press' ),
		'fallback_cb'          => 'quiet_press_twin_pages',
	)
);
?>
<p><?php /* translators: %1$s: the site's name. */ echo esc_html( sprintf( __( '%1$s is written in Haxe with WordPressHx.', 'quiet-press' ), get_bloginfo( 'name' ) ) ); ?></p></footer>
<?php wp_footer(); ?>
</body>
</html>
