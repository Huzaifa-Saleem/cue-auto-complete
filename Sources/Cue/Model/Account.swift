import Foundation

/// A signed-in user. Local for now; the shape is ready for a remote backend.
struct Account: Codable, Equatable {
    var name: String
    var email: String
    var provider: String   // "email" | "apple"

    var initials: String {
        let source = name.isEmpty ? email : name
        let parts = source.split(separator: " ")
        if parts.count >= 2, let a = parts.first?.first, let b = parts.last?.first {
            return "\(a)\(b)".uppercased()
        }
        return String(source.prefix(2)).uppercased()
    }

    var displayName: String { name.isEmpty ? email : name }
}
