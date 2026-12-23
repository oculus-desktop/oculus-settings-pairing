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

# The small icon of a paired computer in the list
foreach scale : ['', '@2']
    install_data(
        'icons/computer-paired.svg',
        install_dir: get_option('datadir') / 'icons' / 'hicolor' / ('32x32' + scale) / 'apps',
        rename: 'com.oculusdesktop.settings.pairing.computer.svg'
    )
endforeach
