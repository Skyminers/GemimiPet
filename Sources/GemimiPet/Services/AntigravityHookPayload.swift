import Foundation

// MARK: - Antigravity Hook Payload & Live Companion State

public enum AntigravityActivityPhase: Equatable {
    case idle
    case thinking(workspace: String?)
    case editingCode(fileName: String?)
    case runningCommand
    case researching(label: String)
    case backgroundTask(label: String)
    case awaitingUser(prompt: String?)
}

public struct AntigravityHookPayload: Decodable {
    public struct ToolCallInfo: Decodable {
        public var id: String?
        public var name: String?
        public var args: [String: AnyDecodableValue]?
    }

    public var hookEventName: String?
    public var conversationId: String?
    public var rootConversationId: String?
    public var artifactDirectoryPath: String?
    public var workspacePaths: [String]?
    public var cwd: String?
    public var modelName: String?
    public var lastUserInput: String?
    public var toolCall: ToolCallInfo?
    public var error: String?
    public var terminationReason: String?
    public var fullyIdle: Bool?
    /// Index of the model call within the current turn (`0` = the user just sent something).
    public var invocationNum: Int?
}

public enum AnyDecodableValue: Decodable, Equatable {
    case string(String)
    case bool(Bool)
    case number(Double)
    case array([AnyDecodableValue])
    case object([String: AnyDecodableValue])
    case other

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .string(str)
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let n = try? container.decode(Double.self) {
            self = .number(n)
        } else if let arr = try? container.decode([AnyDecodableValue].self) {
            self = .array(arr)
        } else if let dict = try? container.decode([String: AnyDecodableValue].self) {
            self = .object(dict)
        } else {
            self = .other
        }
    }

    public var stringValue: String? {
        if case let .string(s) = self { return s }
        return nil
    }

    public var boolValue: Bool? {
        if case let .bool(b) = self { return b }
        return nil
    }

    public var numberValue: Double? {
        if case let .number(n) = self { return n }
        return nil
    }

    public var arrayValue: [AnyDecodableValue]? {
        if case let .array(a) = self { return a }
        return nil
    }

    public var objectValue: [String: AnyDecodableValue]? {
        if case let .object(d) = self { return d }
        return nil
    }
}
