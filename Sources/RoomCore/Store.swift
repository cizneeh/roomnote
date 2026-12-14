import Darwin
import Foundation

package struct Stale: LocalizedError {
  package init() {}
  package var errorDescription: String? { "別の編集があります" }
}

package struct Capture: Codable {
  package var id: String
  package var revision: Int
  package var house: House
  package var plan: Plan
  package var unit = "cm"
  package var coordinates = "右が+x、下が+y。カメラは上が0°、時計回り、水平画角。"
  package var request = "同名のJPEGを構図の基準に、家具の寸法・配置・開口と視点を保った自然な室内写真。"
}

package struct Store {
  package let root: URL
  package var db: URL { root.appendingPathComponent("room.json") }
  package var views: URL { root.appendingPathComponent("views", isDirectory: true) }
  private let fm = FileManager.default
  package static var defaultRoot: URL {
    if let path = ProcessInfo.processInfo.environment["ROOMNOTE_DATA"] {
      return URL(fileURLWithPath: path, isDirectory: true)
    }
    let bundle = Bundle.main.bundleURL.resolvingSymlinksInPath()
    var folder =
      bundle.pathExtension == "app"
      ? bundle.deletingLastPathComponent()
      : URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        .deletingLastPathComponent()
    for _ in 0..<7 {
      if FileManager.default.fileExists(atPath: folder.appendingPathComponent("Package.swift").path)
        && FileManager.default.fileExists(
          atPath: folder.appendingPathComponent("Sources/RoomCore").path)
      {
        return folder.appendingPathComponent("data")
      }
      folder = folder.deletingLastPathComponent()
    }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Roomnote")
  }
  package init(_ url: URL = Store.defaultRoot) throws {
    root = url
    for dir in [root, root.appendingPathComponent("backup"), views] {
      try fm.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    try locked {
      let seed = root.appendingPathComponent("initial.json")
      if !fm.fileExists(atPath: seed.path) {
        let initial = fm.fileExists(atPath: db.path) ? try load() : Document.sample()
        try write(Self.json(initial), to: seed)
      }
      if !fm.fileExists(atPath: db.path) {
        _ = try initial()
        try fm.copyItem(at: seed, to: db)
      }
    }
  }
  package static func json<T: Encodable>(_ value: T) throws -> Data {
    let e = JSONEncoder()
    e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    return try e.encode(value)
  }
  private func write(_ data: Data, to file: URL) throws {
    try data.write(to: file, options: .atomic)
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
  }
  private func locked<T>(_ body: () throws -> T) throws -> T {
    let fd = Darwin.open(
      root.appendingPathComponent(".roomnote.lock").path, O_RDWR | O_CREAT, 0o600)
    guard fd >= 0 else { throw RoomError("保存先に書き込めません") }
    defer { Darwin.close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw RoomError("保存先をロックできません") }
    defer { flock(fd, LOCK_UN) }
    return try body()
  }
  package func load() throws -> Document { try decode(db) }
  package func initial() throws -> Document {
    try decode(root.appendingPathComponent("initial.json"))
  }
  private func decode(_ url: URL) throws -> Document {
    let doc = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
    try doc.validate()
    return doc
  }
  @discardableResult package func save(_ doc: Document) throws -> Document {
    try locked {
      let current = try load()
      guard current.revision == doc.revision else { throw Stale() }
      var next = doc
      try next.validate()
      next.revision += 1
      let dir = root.appendingPathComponent("backup")
      try write(Data(contentsOf: db), to: dir.appendingPathComponent("\(doc.revision).json"))
      try write(Self.json(next), to: db)
      let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
      let sorted = files.filter {
        $0.pathExtension == "json" && Int($0.deletingPathExtension().lastPathComponent) != nil
      }.sorted {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending
      }
      for old in sorted.dropFirst(50) { try? fm.removeItem(at: old) }
      return next
    }
  }
  package func capture(_ doc: Document, jpeg: Data) throws -> URL {
    guard jpeg.starts(with: [0xff, 0xd8]), jpeg.count > 500 else {
      throw RoomError("JPEGの作成に失敗しました")
    }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let id = formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")
      .replacingOccurrences(of: ".", with: "-")
    return try locked {
      let shot = Capture(id: id, revision: doc.revision, house: doc.house, plan: doc.plan)
      let image = views.appendingPathComponent(id + ".jpg")
      guard !fm.fileExists(atPath: image.path) else { throw RoomError("保存を再試行してください") }
      try write(jpeg, to: image)
      try write(Self.json(shot), to: views.appendingPathComponent(id + ".json"))
      try write(
        Self.json(["id": id, "plan": doc.plan.name]),
        to: views.appendingPathComponent("latest.json"))
      return image
    }
  }
}
