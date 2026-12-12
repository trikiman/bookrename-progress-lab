import Foundation
import SwiftUI
import AVFoundation

@main
struct ProgressLabApp: App {
    @StateObject private var model = LabModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Изолированная лаборатория").font(.title2.bold())
                    Text("Только собственный тестовый звук. Рабочий BookPlayer и его книги недоступны этому приложению.")
                        .font(.callout).foregroundStyle(.secondary)
                    Text("Тестовый сигнал · 120 секунд").font(.headline)
                    ProgressView(value: model.position, total: max(model.duration, 1))
                    Text(String(format: "%.2f / %.2f с", model.position, model.duration))
                        .font(.system(.title3, design: .monospaced))
                    HStack {
                        Button(model.playing ? "Пауза" : "Воспроизвести") { model.toggle() }
                            .buttonStyle(.borderedProminent)
                        Button("+5 с") { model.seekForward() }.buttonStyle(.bordered)
                    }
                    Button("Экспортировать позицию") { model.manualExport() }
                        .buttonStyle(.bordered)
                    Text(model.status).font(.footnote).textSelection(.enabled)
                    Text("Автоответ на запрос работает только пока это окно активно. Старый JSON не является свежим ответом.")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(24)
                .navigationTitle("Progress Lab")
            }
            .onAppear { model.active = scenePhase == .active }
            .onChange(of: scenePhase) { phase in model.active = phase == .active }
        }
    }
}

@MainActor
final class LabModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var position: Double = 0
    @Published var duration: Double = 120
    @Published var playing = false
    @Published var status = "Подготовка отдельного тестового звука…"
    var active = false
    private var completedSuccessfully = false
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var exchange: URL?
    private var lastRequest: String?
    private let instanceID: String
    private let bookID: String

    override init() {
        let defaults = UserDefaults.standard
        instanceID = Self.identity("labInstance", defaults: defaults)
        bookID = Self.identity("testBook", defaults: defaults)
        super.init()
        do {
            guard Bundle.main.bundleIdentifier == ProgressExporter.bundleID else {
                throw LabError.invalidBundle
            }
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let test = documents.appendingPathComponent("Test", isDirectory: true)
            let exchange = documents.appendingPathComponent("ProgressExchange", isDirectory: true)
            try FileManager.default.createDirectory(at: test, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: exchange, withIntermediateDirectories: true)
            self.exchange = exchange
            let sound = test.appendingPathComponent("sample.wav")
            if !FileManager.default.fileExists(atPath: sound.path) {
                try Self.testWave().write(to: sound, options: .atomic)
            }
            let player = try AVAudioPlayer(contentsOf: sound)
            player.delegate = self
            player.volume = 0.08
            player.prepareToPlay()
            self.player = player
            self.duration = player.duration
            self.status = "Готово. Documents/ProgressExchange · без backup"
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("--ci-near-end") {
                player.currentTime = max(0, player.duration - 0.5)
            }
            if ProcessInfo.processInfo.arguments.contains("--ci-autoplay") {
                guard player.play() else { throw LabError.playbackFailed }
            }
            #endif
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            status = "Ошибка подготовки: \(error.localizedDescription)"
        }
    }

    private enum LabError: Error { case invalidBundle, playbackFailed, requestTooLarge }

    private static func identity(_ key: String, defaults: UserDefaults) -> String {
        if let value = defaults.string(forKey: key), UUID(uuidString: value) != nil { return value }
        let value = UUID().uuidString
        defaults.set(value, forKey: key)
        return value
    }

    func toggle() {
        guard let player else { return }
        if player.isPlaying { player.pause() }
        else {
            if completedSuccessfully {
                player.currentTime = 0
                completedSuccessfully = false
            }
            if !player.play() { status = "Не удалось запустить тестовый звук" }
        }
        tick()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.completedSuccessfully = flag
            self.playing = false
            if flag { self.position = self.duration }
            else { self.status = "Воспроизведение завершилось с ошибкой" }
        }
    }

    func seekForward() {
        guard let player else { return }
        player.currentTime = min(player.duration, player.currentTime + 5)
        tick()
    }

    func manualExport() {
        do {
            try export(ExportRequest(requestID: UUID().uuidString, requestedAt: Date().timeIntervalSince1970))
        } catch { status = "Ошибка экспорта: \(error.localizedDescription)" }
    }

    private func export(_ request: ExportRequest) throws {
        guard let player, let exchange else { throw LabError.playbackFailed }
        let current = completedSuccessfully ? player.duration : player.currentTime
        let state = ListeningState(bookID: bookID, relativePath: "Test/sample.wav",
            positionSeconds: current, durationSeconds: player.duration,
            finished: completedSuccessfully)
        try ProgressExporter(instanceID: instanceID).respond(to: request, state: state,
            now: Date().timeIntervalSince1970, directory: exchange)
        lastRequest = request.requestID
        status = String(format: "Свежий ответ: %.2f с · progress.json", current)
    }

    private func tick() {
        guard let player else { return }
        position = completedSuccessfully ? player.duration : player.currentTime
        playing = player.isPlaying
        guard active, let exchange else { return }
        let requestFile = exchange.appendingPathComponent("request.json")
        guard FileManager.default.fileExists(atPath: requestFile.path) else { return }
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: requestFile.path)
            guard let size = attributes[.size] as? NSNumber, size.intValue <= 4096 else {
                throw LabError.requestTooLarge
            }
            let data = try Data(contentsOf: requestFile)
            guard data.count <= 4096 else { throw LabError.requestTooLarge }
            let request = try JSONDecoder().decode(ExportRequest.self, from: data)
            guard request.requestID != lastRequest else { return }
            try export(request)
        } catch { status = "Запрос отклонён; прежний ответ не обновлён" }
    }

    private static func testWave() -> Data {
        // Original synthetic mono PCM tone, not a copied or user audiobook.
        let rate: UInt32 = 8000
        let frames = Int(rate) * 120
        let byteCount = UInt32(frames * 2)
        var wave = Data()
        func text(_ value: String) { wave.append(contentsOf: value.utf8) }
        func u32(_ value: UInt32) { var v = value.littleEndian; withUnsafeBytes(of: &v) { wave.append(contentsOf: $0) } }
        func u16(_ value: UInt16) { var v = value.littleEndian; withUnsafeBytes(of: &v) { wave.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + byteCount); text("WAVEfmt "); u32(16)
        u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        text("data"); u32(byteCount)
        for i in 0..<frames {
            let value = Int16(sin(Double(i) * 2 * .pi * 220 / Double(rate)) * 3000)
            u16(UInt16(bitPattern: value))
        }
        return wave
    }
}
