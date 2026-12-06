import Foundation
import OpenAtmosKit

/// The app binary doubles as a CLI and, with `mcp`, an MCP server on stdio.
/// Commands are carried to the running app so one process owns the database:
/// the CLI writes a request file and the app answers with a response file.
enum CLI {
    static var arguments: [String] { Array(CommandLine.arguments.dropFirst()) }

    /// True when this process was started to run a command, not the app.
    static var wantsToRun: Bool {
        CLIArguments.parse(arguments) != nil
    }

    static func run() {
        guard let command = CLIArguments.parse(arguments) else { return }
        switch command {
        case .mcp:
            MCPServer().run()
        case .help:
            print(CLIArguments.usage)
        default:
            print(Bridge.send(command))
        }
    }
}

/// The CLI side of the bridge: send a command, wait for the app's answer.
enum Bridge {
    static let folder = URL.applicationSupportDirectory
        .appending(path: "OpenAtmos", directoryHint: .isDirectory)
        .appending(path: "cli", directoryHint: .isDirectory)
    static let notification = Notification.Name("com.openatmos.cli.request")

    static func send(_ command: CLICommand, timeout: TimeInterval = 5) -> String {
        let id = UUID().uuidString
        let request = folder.appending(path: "\(id).request.json")
        let response = folder.appending(path: "\(id).response.json")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        guard let data = try? JSONEncoder().encode(command) else {
            return "Could not encode the command."
        }
        do {
            try data.write(to: request)
        } catch {
            return "Could not write the request: \(error.localizedDescription)"
        }

        DistributedNotificationCenter.default().post(
            name: notification, object: nil, userInfo: ["id": id]
        )

        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            if let text = try? String(contentsOf: response, encoding: .utf8) {
                try? FileManager.default.removeItem(at: request)
                try? FileManager.default.removeItem(at: response)
                return text
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        try? FileManager.default.removeItem(at: request)
        return "OpenAtmos did not answer. Is the app running?"
    }
}

/// The app side of the bridge: run the command against the model, answer.
@MainActor
enum BridgeServer {
    static weak var model: AppModel?
    private static var installed = false
    private static var activity: NSObjectProtocol?

    static func install() {
        guard !installed else { return }
        installed = true
        // App Nap defers distributed notifications, which makes the CLI time
        // out silently once the app sits idle in the background. Holding this
        // activity keeps the app responsive; the Mac can still sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Listening for CLI commands"
        )
        DistributedNotificationCenter.default().addObserver(
            forName: Bridge.notification, object: nil, queue: .main
        ) { note in
            guard let id = note.userInfo?["id"] as? String else { return }
            MainActor.assumeIsolated {
                answer(id)
            }
        }
    }

    private static func answer(_ id: String) {
        let request = Bridge.folder.appending(path: "\(id).request.json")
        let response = Bridge.folder.appending(path: "\(id).response.json")
        guard let data = try? Data(contentsOf: request),
              let command = try? JSONDecoder().decode(CLICommand.self, from: data) else {
            return
        }
        let text = model?.cliText(for: command) ?? "The app is still starting."
        try? text.write(to: response, atomically: true, encoding: .utf8)
    }
}

/// A small MCP server over stdio, exposing the CLI as three tools.
/// Protocol: JSON-RPC 2.0, one message per line.
final class MCPServer {
    func run() {
        while let line = readLine() {
            guard let data = line.data(using: .utf8),
                  let message = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            else { continue }
            handle(message)
        }
    }

    private func handle(_ message: [String: Any]) {
        let id = message["id"]
        let method = message["method"] as? String ?? ""
        switch method {
        case "initialize":
            respond(id: id, result: [
                "protocolVersion": "2024-11-05",
                "capabilities": ["tools": [:]],
                "serverInfo": ["name": "OpenAtmos", "version": "1.0"],
            ])
        case "notifications/initialized":
            break
        case "tools/list":
            respond(id: id, result: ["tools": Self.tools])
        case "tools/call":
            let params = message["params"] as? [String: Any] ?? [:]
            let name = params["name"] as? String ?? ""
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            respond(id: id, result: [
                "content": [["type": "text", "text": call(name, arguments)]],
            ])
        case "ping":
            respond(id: id, result: [:])
        default:
            if id != nil {
                respond(id: id, error: ["code": -32601, "message": "Unknown method \(method)"])
            }
        }
    }

    private func call(_ name: String, _ arguments: [String: Any]) -> String {
        switch name {
        case "openatmos_list_jobs":
            return Bridge.send(.list)
        case "openatmos_list_presets":
            return Bridge.send(.presets)
        case "openatmos_convert":
            let paths = (arguments["paths"] as? [String] ?? []).map { URL(fileURLWithPath: $0) }
            let format = arguments["format"] as? String
            return Bridge.send(.convert(paths: paths, format: format))
        default:
            return "Unknown tool \(name)"
        }
    }

    private func respond(id: Any?, result: [String: Any]) {
        send(["jsonrpc": "2.0", "id": id ?? NSNull(), "result": result])
    }

    private func respond(id: Any?, error: [String: Any]) {
        send(["jsonrpc": "2.0", "id": id ?? NSNull(), "error": error])
    }

    private func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else { return }
        print(text)
        fflush(stdout)
    }

    static let tools: [[String: Any]] = [
        [
            "name": "openatmos_list_jobs",
            "description": "List recent conversions with their state, format, and time.",
            "inputSchema": ["type": "object", "properties": [:]],
        ],
        [
            "name": "openatmos_list_presets",
            "description": "List the built-in and saved presets.",
            "inputSchema": ["type": "object", "properties": [:]],
        ],
        [
            "name": "openatmos_convert",
            "description": "Convert media files to a format, in the running app.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "paths": ["type": "array", "items": ["type": "string"]],
                    "format": ["type": "string"],
                ],
                "required": ["paths"],
            ],
        ],
    ]
}
