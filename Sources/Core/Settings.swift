import Foundation

struct Settings: Codable, Equatable {
    var shortcut: Shortcut?
    var pocket = false

    private static var path: String { Place.home + "/settings.json" }
    static var now: Settings {
        guard let text = try? Files.read(path), var settings = try? JSONDecoder().decode(Settings.self, from: Data(text.utf8)) else { return Settings() }
        if settings.shortcut?.isUsable == false { settings.shortcut = nil }
        return settings
    }
    func save() throws {
        let new = "\(Self.path).\(Place.process)"
        try Files.write(String(decoding: JSONEncoder().encode(self), as: UTF8.self), to: new)
        guard Disk.rename(new, Self.path) == 0 else { throw Trouble.disk() }
    }
}
