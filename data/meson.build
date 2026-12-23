foreach size : ['32', '48']
    foreach scale : ['', '@2']
        install_data(
            join_paths('icons', size + '.svg'),
            install_dir: get_option('datadir') / 'icons' / 'hicolor' / size + 'x' + size + scale / 'apps',
            rename: 'com.oculusdesktop.settings.pairing.svg'
        )
    endforeach
endforeach
