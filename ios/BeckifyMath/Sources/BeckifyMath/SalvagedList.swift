import Foundation

/// Decodes a stored JSON array one entry at a time, so an entry this version
/// cannot read (a tool that was removed, say) does not discard the others.
public struct SalvagedList<Element: Decodable> {
    public let items: [Element]
    /// True when something was unreadable. Keep a copy of the original data
    /// before writing `items` back.
    public let lostEntries: Bool

    private struct Entry: Decodable {
        let value: Element?

        init(from decoder: Decoder) throws {
            value = try? Element(from: decoder)
        }
    }

    public init(data: Data) {
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            items = []
            lostEntries = true
            return
        }
        items = entries.compactMap(\.value)
        lostEntries = items.count != entries.count
    }
}
