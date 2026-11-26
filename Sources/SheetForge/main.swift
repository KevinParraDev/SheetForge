import Foundation

// Con "pack" o "inspect" funciona en la terminal; sin argumentos abre la ventana
let arguments = Array(CommandLine.arguments.dropFirst())

if arguments.first == "snapshot" {
    exit(MainActor.assumeIsolated { Snapshot.run(Array(arguments.dropFirst())) })
}

if let first = arguments.first, ["pack", "inspect", "install-importer", "check", "--help", "-h"].contains(first) {
    exit(CLI.run(first.hasPrefix("-") ? [] : arguments))
}

SheetForgeApp.main()
