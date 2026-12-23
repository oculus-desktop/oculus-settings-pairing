foreach size : ['32', '48']
    foreach scale : ['', '@2']
        theme_dir = '@0@x@0@@1@'.format(size, scale)
        install_data(
            join_paths('icons', size + '.svg'),
            install_dir: get_option('datadir') / 'icons' / 'hicolor' / theme_dir / 'apps',
            rename: 'com.oculusdesktop.settings.pairing.svg'
        )
    endforeach
endforeach
