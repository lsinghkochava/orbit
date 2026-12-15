import Foundation
import OrbitCore

let store = TodoStore()
let protocolVersion = "2025-06-18"

func send(_ message: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
    FileHandle.standardOutput.write(data + Data("\n".utf8))
}

func reply(_ id: Any, result: [String: Any]) {
    send(["jsonrpc": "2.0", "id": id, "result": result])
}

func handle(_ request: [String: Any]) {
    let method = request["method"] as? String ?? ""
    guard let id = request["id"] else { return }
    let params = request["params"] as? [String: Any] ?? [:]

    switch method {
    case "initialize":
        let requested = params["protocolVersion"] as? String
        reply(id, result: [
            "protocolVersion": requested ?? protocolVersion,
            "capabilities": ["tools": [:]],
            "serverInfo": ["name": "orbit", "version": "0.2.0"],
            "instructions": "Orbit is the user's personal todo app. Use these tools to list, add, complete, reschedule and set reminders on their todos.",
        ])
    case "ping":
        reply(id, result: [:])
    case "tools/list":
        reply(id, result: ["tools": MCPTools.definitions])
    case "tools/call":
        let name = params["name"] as? String ?? ""
        let args = params["arguments"] as? [String: Any] ?? [:]
        do {
            let text = try MCPTools.call(name, args, store: store)
            reply(id, result: ["content": [["type": "text", "text": text]]])
        } catch {
            reply(id, result: ["content": [["type": "text", "text": error.localizedDescription]], "isError": true])
        }
    default:
        send(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "Method not found: \(method)"]])
    }
}

while let line = readLine() {
    guard let data = line.data(using: .utf8),
          let request = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
    handle(request)
}
