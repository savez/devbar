import SwiftUI
import AppKit
import DevbarCore

/// Area Container dei Dettagli: un blocco per motore (Kiri, profili colima), quelli accesi prima.
struct ContainersDetails: View {
    let actions: PanelActions

    var body: some View {
        let blocks = blocks
        Group {
            if !blocks.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(blocks) { b in
                            if b.id != blocks.first?.id { Divider() }
                            EngineBlock(engine: b.engine, feature: b.feature, actions: actions)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else if actions.colima.panel.kind == .initOnly {
                VStack(spacing: 12) {
                    EmptyArea(title: "Nessun motore di container", message: "Installa colima per eseguire container Docker.")
                    Button("Installa colima") { Task { await actions.colima.installColima(from: .details) } }
                        .disabled(actions.colima.busy)
                        .padding(.bottom, 24)
                }
            } else {
                EmptyArea(title: "Container", message: "Nessun dato su colima o Kiri.")
            }
        }
        .task { await actions.pollContainers() }
    }

    private struct Block: Identifiable {
        let engine: ContainerEngine
        let feature: any ContainerFeature
        var id: String { engine.id }
    }

    private var blocks: [Block] {
        let features: [any ContainerFeature] = [actions.kiri, actions.colima]
        let all = features.flatMap { f in f.engines.map { Block(engine: $0, feature: f) } }
        return all.filter(\.engine.isOn) + all.filter { !$0.engine.isOn }
    }
}

/// Stato e consumi di un motore, poi i suoi container per progetto.
private struct EngineBlock: View {
    let engine: ContainerEngine
    let feature: any ContainerFeature
    let actions: PanelActions

    var body: some View {
        let busy = feature.busy
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text(engine.title).font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(engine.isOn ? .primary : .secondary)
                Text(engine.stateLabel).foregroundStyle(engine.state == .running ? Tone.ok.color : .secondary)
                Spacer(minLength: 12)
                if busy { ProgressView().controlSize(.small) }
                if engine.id == "kiri" {
                    Button("Apri Kiri") { Task { await actions.kiri.openApp() } }.disabled(busy)
                }
                Button(engine.toggleTitle) { Task { await feature.toggle(engine) } }.disabled(busy)
            }
            if engine.runningCount > 0, !engine.containers.isEmpty {
                HStack(spacing: 28) {
                    UsageBar(label: "CPU", text: engine.cpuText, fraction: engine.cpuFraction)
                    UsageBar(label: "RAM", text: engine.memoryText, fraction: engine.memoryFraction)
                }
            }
            if let m = engine.emptyMessage { Text(m).foregroundStyle(.secondary) }
            ForEach(engine.groups) { g in
                GroupBlock(group: g, engineID: engine.id, feature: feature, actions: actions)
            }
        }
    }
}

/// Consumo sul totale del motore.
private struct UsageBar: View {
    let label: String
    let text: String
    let fraction: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(text).monospacedDigit()
            }
            .font(.system(size: 12))
            Capsule().fill(Color.secondary.opacity(0.18)).frame(height: 5)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule().fill((fraction >= 0.9 ? Tone.action : .info).color)
                            .frame(width: max(5, g.size.width * fraction))
                    }
                }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Progetto compose: intestazione che apre e chiude, poi una riga per container.
private struct GroupBlock: View {
    let group: ContainerGroup
    let engineID: String
    let feature: any ContainerFeature
    let actions: PanelActions

    var body: some View {
        let key = "\(engineID)/\(group.id)"
        let expanded = (group.runningCount > 0) != actions.toggledGroups.contains(key)
        VStack(alignment: .leading, spacing: 0) {
            Button {
                actions.toggledGroups.formSymmetricDifference([key])
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                        .frame(width: 12)
                    Text(group.title).font(Typo.title).lineLimit(1)
                    Text(group.countLabel).font(Typo.note).foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "aperto" : "chiuso")
            if expanded {
                ForEach(group.containers) { c in
                    ContainerLine(container: c, label: group.label(c), feature: feature)
                }
            }
        }
    }
}

private struct ContainerLine: View {
    let container: ContainerInfo
    let label: String
    let feature: any ContainerFeature

    var body: some View {
        let c = container
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(c.running || c.tone == .action ? c.tone.color : .clear)
                    .overlay(Circle().strokeBorder(c.running || c.tone == .action ? .clear : Color.secondary, lineWidth: 1))
                    .frame(width: 8, height: 8)
                Text(label).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(c.running ? .primary : .secondary)
                if c.stateLabel != "acceso" {
                    Text(c.stateLabel).font(Typo.note).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .help("\(c.name)\n\(c.image)")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(c.stateLabel)")
            Spacer(minLength: 0)
            ports.frame(width: 92, alignment: .leading)
            Group {
                Text(c.running ? String(format: "%.1f%%", c.cpuPercent) : "")
                    .frame(width: 52, alignment: .trailing).help("CPU: 100% è un core")
                Text(c.running ? Fmt.memory(c.memoryBytes) : "")
                    .frame(width: 60, alignment: .trailing).help("RAM")
            }
            .monospacedDigit()
            HStack(spacing: 12) {
                Button("Log") { Task { await feature.openLogs(c) } }
                Button(c.running ? "Ferma" : "Avvia") { Task { await feature.toggle(c) } }
                    .frame(width: 42, alignment: .leading)
            }
            .buttonStyle(.link).disabled(feature.busy)
        }
        .font(.system(size: 12))
        .padding(.leading, 18).padding(.vertical, 5)
    }

    /// La prima porta in riga, le altre in un menu.
    private var ports: some View {
        HStack(spacing: 6) {
            if let p = container.ports.first {
                if let url = p.url {
                    Button(":\(String(p.host))") { NSWorkspace.shared.open(url) }
                        .buttonStyle(.link).help("Apri \(url.absoluteString)")
                } else {
                    Text(":\(String(p.host))").foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
            if container.ports.count > 1 {
                Menu("+\(container.ports.count - 1)") {
                    ForEach(container.ports.dropFirst(), id: \.self) { p in
                        Button(":\(String(p.host))") { if let u = p.url { NSWorkspace.shared.open(u) } }
                            .disabled(p.url == nil)
                    }
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .foregroundStyle(.secondary).help("Altre porte")
            }
        }
        .monospacedDigit()
    }
}
