# The plug's icon, and the small icon of a paired computer
foreach name, suffix : {'pairing': '', 'computer': '.computer'}
    foreach size : ['16', '24', '32', '48', '64', '128']
        foreach scale : ['', '@2']
            theme_dir = '@0@x@0@@1@'.format(size, scale)
            install_data(
                join_paths('icons', name, size + '.svg'),
                install_dir: get_option('datadir') / 'icons' / 'hicolor' / theme_dir / 'apps',
                rename: 'com.oculusdesktop.settings.pairing' + suffix + '.svg'
            )
        endforeach
    endforeach
endforeach
