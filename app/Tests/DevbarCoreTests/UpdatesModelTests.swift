import Testing
import Foundation
@testable import DevbarCore

@MainActor private final class FakeNotifier: UpdateNotifying {
    var posted: [UpdateNotice] = []
    func post(_ notice: UpdateNotice) { posted.append(notice) }
}

@MainActor @Suite struct UpdatesModelTests {
    let runner = FakeActions()
    private let notifier = FakeNotifier()
    let defaults = UserDefaults(suiteName: "devbar-tests-\(UUID().uuidString)")!
    let update = ["run", "self-update", "--yes"]

    private func model() -> UpdatesModel {
        let m = UpdatesModel(runner: runner, defaults: defaults, idlePoll: 0.01, installGrace: 0)
        m.notifier = notifier
        return m
    }

    private func checks(_ latest: String = "0.23.0") throws -> AllChecks {
        try AllChecks.decode(Data(allJSON(["devbar": row("action", rc: 0, count: 1, extra: #","installed":"0.22.0","latest":"\#(latest)""#)]).utf8))
    }

    @Test func notifiesOncePerReleaseWithoutInstalling() async throws {
        let m = model()
        await m.handle(try checks(), autoUpdate: false)
        await m.handle(try checks(), autoUpdate: false)
        #expect(notifier.posted == [.available(DevbarRelease(installed: "0.22.0", latest: "0.23.0"))])
        #expect(notifier.posted[0].body.contains("v0.22.0 → v0.23.0"))
        #expect(!runner.calls.contains(update))
        await m.handle(try checks("0.24.0"), autoUpdate: false)
        #expect(notifier.posted.count == 2)
    }

    @Test func autoUpdateInstallsAndTellsAfterTheRestart() async throws {
        #expect(ActionTimeout.isLong(update))
        defaults.set("0.23.0", forKey: UpdatesModel.installingKey)
        let m = model()
        m.started(version: "0.23.0")
        m.started(version: "0.23.0")
        #expect(notifier.posted == [.updated("0.23.0")])
    }

    /// Installazione lanciata ma app mai chiusa: errore, non "in corso" per sempre.
    @Test func installThatNeverRestartsTheAppIsAFailure() async throws {
        runner.responses["run self-update --yes"] = (0, #"{"tool":"devbar","version":"0.23.0","started":true}"#)
        let m = model()
        await m.update()
        #expect(!m.updating && m.error != nil)
        #expect(defaults.string(forKey: UpdatesModel.installingKey) == nil)
    }

    /// Un'installazione fallita non deve ripartire da sola a ogni riavvio.
    @Test func failedAutoUpdateIsNotRetried() async throws {
        runner.responses["run self-update --yes"] = (2, #"{"error":"download fallito"}"#)
        let m = model()
        await m.handle(try checks(), autoUpdate: true)
        await m.handle(try checks(), autoUpdate: true)
        #expect(runner.calls.filter { $0 == update }.count == 1)
        #expect(m.error == "download fallito" && !m.updating)
        #expect(notifier.posted.first == .failed("download fallito"))
    }

    @Test func waitsForRunningActions() async throws {
        let locks = SectionLocks()
        runner.responses["run self-update --yes"] = (2, "{}")
        let m = UpdatesModel(runner: runner, locks: locks, defaults: defaults, idlePoll: 0.01)
        var task: Task<Void, Never>?
        _ = await locks.occupy(["run", "engine-start", "omlx"]) {
            task = Task { await m.update() }
            try? await Task.sleep(nanoseconds: 50_000_000)
            #expect(m.updating && !runner.calls.contains(update))
        }
        await task?.value
        #expect(runner.calls.contains(update))
    }
}
