import Foundation

/// One command for the app binary, when it is run as a CLI or through MCP.
public enum CLICommand: Equatable, Codable {
    case list
    case presets
    case convert(paths: [URL], format: String?)
    case mcp
    case help
}

/// Turns the process arguments into a command. Returns nil for a normal
/// launch (Finder passes things like `-psn_0_…`, which are not commands).
public enum CLIArguments {
    public static let usage = """
    Usage:
      WaveProof list                       Show the conversion history
      WaveProof presets                    Show the available presets
      WaveProof convert <file>… [--format <id>]
                                           Convert media to a format
      WaveProof mcp                        Run an MCP server on stdio

    Commands that touch the app's data need WaveProof to be running.
    """

    public static func parse(_ arguments: [String]) -> CLICommand? {
        guard let first = arguments.first else { return nil }
        switch first {
        case "list": return .list
        case "presets": return .presets
        case "mcp": return .mcp
        case "help", "--help", "-h": return .help
        case "convert":
            var paths: [URL] = []
            var format: String?
            var rest = arguments.dropFirst().makeIterator()
            while let argument = rest.next() {
                if argument == "--format" {
                    format = rest.next()
                } else if !argument.hasPrefix("-") {
                    paths.append(URL(fileURLWithPath: argument))
                }
            }
            guard !paths.isEmpty || format != nil else { return .help }
            return .convert(paths: paths, format: format)
        default:
            return nil
        }
    }
}
