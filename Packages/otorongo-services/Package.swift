// swift-tools-version:6.2
// SPDX-License-Identifier: BSD-2-Clause
import PackageDescription

// The session's services (docs/overview/architecture.md §6.1,
// docs/desktop/services.md §4), with `bootstrapd`, the name service, and
// `otomenu`, which reads any application's menus over MenuWire.
let package = Package(
    name: "otorongo-services",
    products: [
        .executable(name: "bootstrapd", targets: ["bootstrapd"]),
        .executable(name: "otomenu", targets: ["otomenu"]),
        .library(name: "BootstrapCore", targets: ["BootstrapCore"]),
        .executable(name: "lsd", targets: ["lsd"]),
        .executable(name: "pbs", targets: ["pbs"]),
        .executable(name: "notifyd", targets: ["notifyd"]),
        // For the integration tests, which run `pbs`'s server beside a real
        // WindowServer.
        .library(name: "PasteboardCore", targets: ["PasteboardCore", "CPasteboardWayland"]),
        .executable(name: "open", targets: ["open"]),
        .executable(name: "dbus-bridge", targets: ["dbus-bridge"]),
        .library(name: "SettingsHelperCore", targets: ["SettingsHelperCore"]),
        .executable(name: "settings-helper", targets: ["settings-helper"]),
        .library(name: "AuthHelperCore", targets: ["AuthHelperCore"]),
        .executable(name: "auth-helper", targets: ["auth-helper"]),
    ],
    dependencies: [
        .package(path: "../otorongo-platform"),
        .package(path: "../otorongo-ipc"),
    ],
    targets: [
        // `settings-helper`'s plans, policy and handler (docs/desktop/session.md §9): bytes in, a decision out.
        .target(name: "SettingsHelperCore", dependencies: [.product(name: "OtoIPC", package: "otorongo-ipc")],
                swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "SettingsHelperTests", dependencies: ["SettingsHelperCore", .product(name: "OtoIPC", package: "otorongo-ipc")]),
        .executableTarget(name: "settings-helper", dependencies: [
            "SettingsHelperCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        // `auth-helper`'s decisions (docs/desktop/session.md §4): bytes in, a decision out; the daemon is the executable.
        .target(name: "AuthHelperCore", dependencies: [.product(name: "OtoPlatform", package: "otorongo-platform")],
                swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "AuthHelperTests", dependencies: ["AuthHelperCore", .product(name: "OtoPlatform", package: "otorongo-platform")]),
        .executableTarget(name: "auth-helper", dependencies: [
            "AuthHelperCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        // The D-Bus wire format and nothing else (docs/desktop/foreign-apps.md §3.1), for the
        // `dbus-bridge`: a codec, never a bus (docs/overview/architecture.md §8.5).
        .target(name: "DBusWire",
                swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "DBusWireTests", dependencies: ["DBusWire"]),
        // `dbus-bridge` (docs/desktop/foreign-apps.md §3): an application's session "bus", which
        // answers only for what Otorongo implements, and serves GTK windows'
        // menus as MenuWire.
        .target(name: "DBusBridgeCore", dependencies: [
            "DBusWire",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "dbus-bridge", dependencies: [
            "DBusBridgeCore", "DBusWire",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "DBusBridgeTests", dependencies: [
            "DBusBridgeCore", "DBusWire",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ]),
        // What can be launched and how (docs/desktop/services.md §4.4): `lsd` is built on it.
        .target(name: "LaunchServicesCore", dependencies: [
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "lsd", dependencies: [
            "LaunchServicesCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "open", dependencies: [
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "LaunchServicesTests", dependencies: [
            "LaunchServicesCore", "lsd", "open",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ]),
        // The pasteboard service's rules and its transfers (docs/desktop/services.md §4.2).
        .systemLibrary(name: "CPbsWaylandSys", pkgConfig: "wayland-client"),
        .target(name: "CPasteboardWayland", dependencies: ["CPbsWaylandSys"]),
        .executableTarget(name: "pbs", dependencies: [
            "PasteboardCore", .product(name: "OtoIPC", package: "otorongo-ipc"),
            .product(name: "OtoPlatform", package: "otorongo-platform"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .target(name: "PasteboardCore", dependencies: [
            "CPasteboardWayland",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety()]),
        .testTarget(name: "PasteboardTests", dependencies: [
            "PasteboardCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
        ]),
        // Distributed notifications (docs/desktop/services.md §4.3).
        .target(name: "NotifyCore", dependencies: [
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "notifyd", dependencies: [
            "NotifyCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "NotifyTests", dependencies: [
            "NotifyCore", "notifyd", .product(name: "OtoIPC", package: "otorongo-ipc"),
        ]),
        .target(name: "BootstrapCore", dependencies: [
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "bootstrapd", dependencies: [
            "BootstrapCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .executableTarget(name: "otomenu", dependencies: [
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ], swiftSettings: [.strictMemorySafety(), .treatWarning("StrictMemorySafety", as: .error)]),
        .testTarget(name: "BootstrapTests", dependencies: [
            "BootstrapCore", "bootstrapd", "otomenu", "notifyd", "DBusBridgeCore",
            .product(name: "OtoPlatform", package: "otorongo-platform"),
            .product(name: "OtoIPC", package: "otorongo-ipc"),
        ]),
    ]
)
