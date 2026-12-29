page_files = files(
    'Backend.vala',
    'PairDialog.vala',
    'RequestDialog.vala',
    'DetailView.vala',
    'RemoteScreen.vala',
    'Page.vala'
)

switchboard_dep = dependency('orbylissettings')
switchboard_plugsdir = switchboard_dep.get_pkgconfig_variable('plugsdir', define_variable: ['libdir', libdir])

page_deps = [
    dependency('glib-2.0'),
    dependency('gio-2.0'),
    dependency('gobject-2.0'),
    dependency('granite-9'),
    dependency('libadwaita-1'),
    dependency('gtk4', version: '>=4.10'),
    dependency('json-glib-1.0'),
    dependency('gee-0.8'),
    switchboard_dep,
]

shared_module(
    meson.project_name(),
    page_files, 'Plug.vala',
    config_file,
    dependencies: page_deps,
    install: true,
    install_dir: join_paths(switchboard_plugsdir, 'network')
)

# Off-screen screenshots of the page and its dialogs, for checking them without the settings app; built only with
# -Dscreenshot=true
if get_option('screenshot')
    executable(
        'page-shot',
        page_files, 'PageShot.vala',
        config_file,
        dependencies: page_deps
    )
endif
