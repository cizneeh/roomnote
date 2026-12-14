import Foundation
import RoomCore

let usage = """
  roomnote [--plan ID] [--revision N] <command>
    state | inspect | catalog | latest | path
    layout list | use NAME | duplicate SOURCE NAME | door open|closed
    furniture list | move NAME [--dx CM] [--dy CM] [--x CM] [--y CM]
    furniture rotate NAME --degrees N | resize NAME [--w CM] [--d CM] [--h CM]
    furniture add KIND --x CM --y CM [--name NAME] | remove NAME
    camera list | use NAME | set [--x CM] [--y CM] [--angle DEG] [--eye CM] [--tilt DEG] [--fov DEG]
  NAME may be an ID. ROOMNOTE_DATA overrides the data folder.
  """
func show<T: Encodable>(_ v: T) throws { print(String(decoding: try Store.json(v), as: UTF8.self)) }
func run() throws {
  var args = Array(CommandLine.arguments.dropFirst())
  if args.isEmpty || args.contains("--help") {
    print(usage)
    return
  }
  func take() throws -> String {
    guard !args.isEmpty else { throw RoomError(usage) }
    return args.removeFirst()
  }
  func option(_ key: String) throws -> String? {
    guard let i = args.firstIndex(of: "--" + key) else { return nil }
    args.remove(at: i)
    guard i < args.count else { throw RoomError("値が必要です --" + key) }
    return args.remove(at: i)
  }
  func number(_ key: String) throws -> Double? {
    guard let text = try option(key) else { return nil }
    guard let value = Double(text), value.isFinite else { throw RoomError("数値が必要です --" + key) }
    return value
  }
  let store = try Store()
  var doc = try store.load()
  if let revision = try number("revision"), revision != Double(doc.revision) { throw Stale() }
  let previous = doc
  if let key = try option("plan") { try doc.select(key) }
  let command = try take()
  switch command {
  case "path":
    print(store.root.path)
    return
  case "state":
    try show(doc)
    return
  case "latest":
    print(
      String(
        decoding: try Data(contentsOf: store.views.appendingPathComponent("latest.json")),
        as: UTF8.self))
    return
  case "catalog":
    try show(Piece.catalog)
    return
  case "inspect":
    let pairs = doc.plan.items.map { ($0.id, doc.plan.measure($0, in: doc.house)) }
    try show(Dictionary(uniqueKeysWithValues: pairs))
    return
  case "layout":
    switch try take() {
    case "list":
      for p in doc.plans { print(p.id == doc.active ? "*" : " ", p.id, p.name) }
      return
    case "use": try doc.select(take())
    case "duplicate":
      try doc.select(take())
      doc.duplicate(try take())
    case "door":
      let s = try take()
      guard ["open", "closed"].contains(s) else { throw RoomError(usage) }
      doc.plan.open = s == "open"
    default: throw RoomError(usage)
    }
  case "furniture":
    let op = try take()
    if op == "list" {
      try show(doc.plan.items)
      return
    }
    let name = try take()
    if op == "add" {
      guard let item = Piece.catalog.first(where: { $0.kind == name }), let x = try number("x"),
        let y = try number("y")
      else { throw RoomError(usage) }
      var f = item.placed(x, y)
      f.name = try option("name") ?? f.name
      doc.plan.items.append(f)
    } else {
      let i = try doc.plan.index(of: name)
      var f = doc.plan.items[i]
      switch op {
      case "move":
        let dx = try number("dx") ?? 0
        let dy = try number("dy") ?? 0
        f.x = try (number("x") ?? f.x) + dx
        f.y = try (number("y") ?? f.y) + dy
      case "resize":
        f.w = try number("w") ?? f.w
        f.d = try number("d") ?? f.d
        f.h = try number("h") ?? f.h
      case "rotate":
        guard let delta = try number("degrees") else { throw RoomError(usage) }
        f.rotate(by: delta)
      case "remove": doc.plan.items.remove(at: i)
      default: throw RoomError(usage)
      }
      if op != "remove" { doc.plan.items[i] = f }
    }
  case "camera":
    switch try take() {
    case "list":
      try show(doc.plan.views)
      return
    case "use":
      let name = try take()
      guard let c = doc.plan.views.first(where: { $0.name == name }) else {
        throw RoomError("視点がありません")
      }
      doc.plan.camera = c
    case "set":
      var c = doc.plan.camera
      c.x = try number("x") ?? c.x
      c.y = try number("y") ?? c.y
      c.angle = try (number("angle") ?? c.angle).wrapped
      c.eye = try number("eye") ?? c.eye
      c.fov = try number("fov") ?? c.fov
      c.tilt = try number("tilt") ?? c.tilt
      doc.plan.camera = c
    default: throw RoomError(usage)
    }
  default: throw RoomError(usage)
  }
  guard args.isEmpty else { throw RoomError(usage) }
  let saved = try doc == previous ? doc : store.save(doc)
  print(saved.plan.name, "·", saved.revision)
}
do { try run() } catch {
  FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
  exit(1)
}
