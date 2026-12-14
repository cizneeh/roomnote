#if os(iOS)
  import RealityKit
  import RoomCore
  import SwiftUI

  struct HomeAR: View {
    @ObservedObject var model: PhoneModel
    @StateObject private var world = World()
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @State private var reset = false
    @State private var discard = false
    @Environment(\.verticalSizeClass) var height

    var body: some View {
      ZStack {
        Color.black.ignoresSafeArea()
        LiveRoom(world: world, model: model).ignoresSafeArea()
        VStack(spacing: 10) {
          HStack(spacing: 12) {
            Button("閉じる", systemImage: "xmark") {
              if world.mode == .survey || world.adjusting { discard = true } else { dismiss() }
            }.labelStyle(.iconOnly).frame(width: 42, height: 42).background(
              .ultraThinMaterial, in: Circle())
            PlanMenu(model: model).padding(.horizontal, 12).frame(height: 42).background(
              .ultraThinMaterial, in: Capsule())
            Spacer(minLength: 0)
            if world.mode == .viewing || world.mode == .locating || world.mode == .failed {
              Menu {
                if world.mode == .viewing {
                  Button("位置調整", systemImage: "move.3d") { world.beginAdjustment() }.disabled(
                    !world.tracking)
                  Button("追加で歩く", systemImage: "figure.walk") { world.mode = .survey }
                }
                Button("再認識", systemImage: "arrow.clockwise") { world.start() }
                Button("玄関から再登録", systemImage: "door.left.hand.open") { world.start(fresh: true) }
                Button("登録を削除", systemImage: "trash", role: .destructive) { reset = true }
              } label: {
                Image(systemName: "ellipsis").frame(width: 42, height: 42).background(
                  .ultraThinMaterial, in: Circle())
              }
              .disabled(world.adjusting)
            }
          }
          if world.tracking, let room = world.room {
            Text(room).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(
              .vertical, 6
            ).background(.ultraThinMaterial, in: Capsule())
          }
          Spacer(minLength: 0)
          if world.saving {
            ProgressView("保存中").padding(20).background(
              .ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
          } else if world.adjusting {
            adjustment
          } else {
            controls
          }
        }
        .disabled(world.saving).padding(.horizontal, 16).padding(.vertical, 8)
      }
      .onChange(of: model.error) { _, error in
        if let error {
          world.message = error
          model.error = nil
        }
      }
      .alert(
        "Roomnote",
        isPresented: Binding(
          get: { world.message != nil },
          set: { if !$0 { Task { @MainActor in world.message = nil } } })
      ) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(world.message ?? "")
      }
      .confirmationDialog("この家の空間マップを削除しますか？", isPresented: $reset, titleVisibility: .visible) {
        Button("登録を削除", role: .destructive) { world.erase() }
        Button("キャンセル", role: .cancel) {}
      }
      .confirmationDialog("位置合わせを保存せずに閉じますか？", isPresented: $discard, titleVisibility: .visible) {
        Button("保存せず閉じる", role: .destructive) { dismiss() }
        Button("キャンセル", role: .cancel) {}
      }
      .preferredColorScheme(.dark).foregroundStyle(.white).tint(.white)
    }
    @ViewBuilder var controls: some View {
      switch world.mode {
      case .loading: ProgressView()
      case .denied:
        panel {
          Text("カメラのアクセスが必要です")
          Button("設定を開く") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
          }
        }
      case .failed:
        panel { Button("再試行") { world.start() } }
      case .entrance:
        panel {
          let entry = model.doc.house.entrance
          Label(entry.isDoor ? "玄関ドアの中央から室内側へ30 cm" : "間取りの中央・図の上向き", systemImage: "location.north")
          if !world.floorFound || !world.tracking {
            Text("足元から奥の床をゆっくり映してください").font(.subheadline)
          }
          action(
            entry.isDoor ? "廊下を向いて開始" : "開始", enabled: world.floorFound && world.tracking,
            world.register)
        }
      case .locating:
        panel {
          HStack {
            ProgressView()
            Text("登録した場所を認識中")
          }
          Text("登録時に映した窓枠やドアを見回してください").font(.subheadline)
        }
      case .survey:
        panel {
          if !world.tracking {
            Text("追跡を復元中")
          } else {
            Text("家具を見たい部屋までゆっくり歩いてください").font(.subheadline)
            if !world.visited.isEmpty {
              Text(world.visited.joined(separator: "・")).font(.caption).foregroundStyle(.secondary)
                .lineLimit(2)
            }
            if !world.mapped { Text("空間を記録中").font(.caption) }
            HStack {
              Button("位置調整", action: world.beginAdjustment).frame(minWidth: 86)
              action("登録を保存", enabled: world.mapped, world.save)
            }
          }
        }
      case .viewing:
        if !world.tracking {
          panel {
            HStack {
              ProgressView()
              Text("追跡を復元中")
            }
          }
        } else {
          HStack {
            UndoButton(model: model)
              .disabled(model.history.last?.house != model.doc.house)
            if let f = model.current {
              let m = model.plan.measure(f, in: model.doc.house)
              VStack(alignment: .leading, spacing: 4) {
                Text(f.name).font(.headline)
                Text("\(f.w.display) × \(f.d.display) × \(f.h.display) cm").font(
                  .caption.monospacedDigit())
                if let issue = (m.issues + m.warnings).first {
                  Label(issue, systemImage: "exclamationmark.triangle").font(.caption)
                    .foregroundStyle(.yellow)
                }
              }
              Spacer()
              Button("90°回転", systemImage: "rotate.right", action: model.rotate).labelStyle(
                .iconOnly
              ).frame(width: 42, height: 42)
            } else {
              Button("位置調整", action: world.beginAdjustment).padding(.trailing, 12)
            }
          }.padding(6).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }
      }
    }
    func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
      VStack(spacing: height == .compact ? 4 : 14, content: content)
        .font(.subheadline.weight(.semibold)).padding(height == .compact ? 10 : 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }
    func action(_ title: String, enabled: Bool, _ call: @escaping () -> Void) -> some View {
      Button(action: call) {
        Text(title).frame(maxWidth: .infinity).frame(height: 43).background(
          Color.pine, in: Capsule())
      }
      .disabled(!enabled).opacity(enabled ? 1 : 0.45)
    }
    var adjustment: some View {
      panel {
        HStack {
          Button("左", systemImage: "arrow.left") { world.nudge(right: -5) }
          Button("奥", systemImage: "arrow.up") { world.nudge(forward: 5) }
          Text("5 cm").font(.caption)
          Button("手前", systemImage: "arrow.down") { world.nudge(forward: -5) }
          Button("右", systemImage: "arrow.right") { world.nudge(right: 5) }
        }.labelStyle(.iconOnly).buttonStyle(.bordered).buttonRepeatBehavior(.enabled)
        HStack {
          Button("↶ 1°") { world.nudge(degrees: -1) }
          Button("↷ 1°") { world.nudge(degrees: 1) }
          Button("床 −1") { world.nudge(up: -1) }
          Button("床 ＋1") { world.nudge(up: 1) }
        }.font(.subheadline).buttonStyle(.bordered).buttonRepeatBehavior(.enabled)
        HStack {
          Button("戻す", action: world.cancelAdjustment).frame(minWidth: 68)
          action(world.mode == .survey ? "続ける" : "保存", enabled: world.tracking) {
            if world.mode == .survey { world.adjusting = false } else { world.save() }
          }
        }
      }
    }
  }
  private struct LiveRoom: UIViewRepresentable {
    @ObservedObject var world: World
    @ObservedObject var model: PhoneModel
    func makeCoordinator() -> World { world }
    func makeUIView(context: Context) -> ARView {
      let v = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
      world.attach(v, model)
      return v
    }
    func updateUIView(_ v: ARView, context: Context) { world.update(model) }
    static func dismantleUIView(_ v: ARView, coordinator: World) { coordinator.detach() }
  }
#endif
