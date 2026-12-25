# Built only for `meson test`
test(
    'page',
    executable(
        'test-page',
        'PageTest.vala',
        page_files,
        meson.project_source_root() / 'src' / 'Plug.vala',
        config_file,
        dependencies: page_deps,
        build_by_default: false,
    ),
    env: ['GSETTINGS_BACKEND=memory'],
    timeout: 120,
)
