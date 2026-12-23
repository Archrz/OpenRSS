import Foundation
import SQLite3

func send(_ message: [String: Any]) {
    guard
        let data = try? JSONSerialization.data(
            withJSONObject: message, options: [.withoutEscapingSlashes])
    else { return }
    FileHandle.standardOutput.write(data + Data("\n".utf8))
}

func respond(to message: [String: Any]) {
    guard let method = message["method"] as? String, let id = message["id"]
    else { return }
    let params = message["params"] as? [String: Any] ?? [:]
    var result: Any = [String: Any]()
    switch method {
    case "initialize":
        result = [
            "protocolVersion": params["protocolVersion"] as? String
                ?? "2024-11-05",
            "capabilities": ["tools": [String: Any]()],
            "serverInfo": ["name": "watchpost", "version": "0.1.0"],
        ]
    case "tools/list":
        result = [
            "tools": tools.map {
                [
                    "name": $0.name, "title": toolMeta[$0.name]?.title ?? $0.name,
                    "description": $0.description,
                    "annotations": [
                        "readOnlyHint": true, "destructiveHint": false,
                        "idempotentHint": true, "openWorldHint": false,
                    ],
                    "outputSchema": [
                        "type": "object",
                        "properties": toolMeta[$0.name]?.output ?? [:],
                    ] as [String: Any],
                    "inputSchema": [
                        "type": "object", "properties": $0.properties,
                        "required": $0.required,
                    ] as [String: Any],
                ]
            }
        ]
    case "tools/call":
        let output =
            tools.first { $0.name == params["name"] as? String }?.run(
                params["arguments"] as? [String: Any] ?? [:])
            ?? ["error": "Unknown tool"]
        let data = try? JSONSerialization.data(
            withJSONObject: output,
            options: [.sortedKeys, .withoutEscapingSlashes])
        var reply: [String: Any] = [
            "isError": (output as? [String: Any])?["error"] != nil,
            "content": [
                [
                    "type": "text",
                    "text": data.flatMap { String(data: $0, encoding: .utf8) }
                        ?? "{}",
                ]
            ],
        ]
        if let object = output as? [String: Any], object["error"] == nil {
            reply["structuredContent"] = object
        }
        result = reply
    case "ping":
        break
    default:
        send([
            "jsonrpc": "2.0", "id": id,
            "error": ["code": -32601, "message": "Method not found"],
        ])
        return
    }
    send(["jsonrpc": "2.0", "id": id, "result": result])
}

guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK
else {
    FileHandle.standardError.write(
        Data("watchpost-mcp: cannot open \(dbPath)\n".utf8))
    exit(1)
}

sqlite3_busy_timeout(db, 3000)

while let line = readLine() {
    guard let data = line.data(using: .utf8),
        let message = try? JSONSerialization.jsonObject(with: data)
            as? [String: Any]
    else { continue }
    respond(to: message)
}
