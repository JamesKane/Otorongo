# otorongo-devtools

See [docs/overview/architecture.md §6.1](../../docs/overview/architecture.md) for what this package is and what it may depend on, and [docs/dev/build-and-test.md](../../docs/dev/build-and-test.md) for how its tools are used.

## otorongo-bundle

Makes `Name.app` from a built SwiftPM executable: `Contents/<FreeBSD|Linux>/<exe>` (docs/desktop/services.md §5.1), the package's
resource bundles (`Pkg_Target.bundle` on FreeBSD, `.resources` on Linux) in `Contents/Resources`, and an
`Info.plist` from an optional template plus flags.

    swift build -c release --product Foo
    otorongo-bundle --build-dir .build/release --product Foo --identifier org.example.Foo \
        --document-type "name=Foo text;ext=foo;role=Editor;uti=org.example.foo;mime=text/x-foo" \
        --icon-file Foo.png --version 1.0 [--link-resources-into DIR] [--platform Linux]

As a SwiftPM command plugin (verified on Linux with Swift 6.3.1; not yet on FreeBSD, so the CLI above is the
supported path there):

    swift package --allow-writing-to-package-directory otorongo-bundle --product Foo --identifier org.example.Foo
