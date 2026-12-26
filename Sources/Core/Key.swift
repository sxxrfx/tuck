/// One of the twenty keys. It is named after what a US keyboard prints there, so a text's file name never depends on the layout in use.
struct Key: Hashable {
    static let names = "12345QWERTASDFGZXCVB".map(String.init)
    static let codes = [18, 19, 20, 21, 23, 12, 13, 14, 15, 17, 0, 1, 2, 3, 5, 6, 7, 8, 9, 11]
    static let all = names.indices.map { Key(index: $0) }

    let index: Int
    var name: String { Self.names[index] }
    var code: Int { Self.codes[index] }

    init(index: Int) { self.index = index }
    init?(name: String) {
        guard let index = Self.names.firstIndex(of: name.uppercased()) else { return nil }
        self.index = index
    }
    init?(code: Int) {
        guard let index = Self.codes.firstIndex(of: code) else { return nil }
        self.index = index
    }
}
