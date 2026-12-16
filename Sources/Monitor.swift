import SwiftUI

@MainActor final class Monitor: ObservableObject {
    @Published var history = [Reading]()
    private(set) var cpuTasks = [TaskStat]()
    private(set) var ramTasks = [TaskStat]()
    @Published var paused = false { didSet { schedule() } }
    var processesEnabled = true {
        didSet {
            if !processesEnabled {
                cpuTasks = []
                ramTasks = []
            }
        }
    }
    @Published var slow = UserDefaults.standard.bool(forKey:"slow") {
        didSet {
            UserDefaults.standard.set(slow,forKey:"slow")
            schedule()
        }
    }
    var visible = false { didSet { if visible != oldValue { schedule() } } }
    var current: Reading { history.last ?? initial }
    private let initial = Reading()
    private let sampler = Sampler()
    private let queue = DispatchQueue(label:"Pulse.sampling",qos:.utility)
    private var timer: Timer?
    private var generation = 0
    private var busy = false

    private func schedule() {
        timer?.invalidate()
        timer = nil
        generation += 1
        busy = false
        guard visible && !paused else { return }
        queue.async { [sampler] in sampler.reset() }
        sample()
        let t = Timer(timeInterval:slow ? 5 : 2,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        t.tolerance = 0.25
        RunLoop.main.add(t,forMode:.common)
        timer = t
    }

    private func sample() {
        guard !busy else { return }
        busy = true
        let token = generation, include = processesEnabled
        queue.async { [sampler] in
            let (s, tasks) = sampler.read(includeTasks:include)
            let cpu = tasks?.filter { $0.cpu.isFinite }.sorted { $0.cpu > $1.cpu }
            let ram = tasks?.sorted { $0.ram > $1.ram }
            DispatchQueue.main.async {
                guard token == self.generation else { return }
                self.busy = false
                var recent = self.history
                recent.removeAll { s.time.timeIntervalSince($0.time) > 900 || $0.time > s.time }
                if recent.count >= 460 { recent.removeFirst() }
                recent.append(s)
                if self.processesEnabled, let cpu, let ram {
                    self.cpuTasks = cpu
                    self.ramTasks = ram
                }
                self.history = recent
            }
        }
    }
}

enum Metric: Int, CaseIterable, Identifiable {
    case cpu, ram, network, disk, gpu, storage
    var id: Int { rawValue }
    var name: String { ["CPU","メモリ","ネットワーク","ディスク I/O","GPU","ストレージ"][id] }
    var icon: String { ["cpu","memorychip","network","internaldrive","display","externaldrive"][id] }
    var tint: Color { [Color.blue,.purple,.green,.cyan,.orange,.indigo][id] }
    var other: Color { self == .network ? .purple : .orange }
    var dual: Bool { self == .network || self == .disk }
    func values(_ s: Reading) -> [Double] {
        switch self {
        case .cpu: return [s.cpu]
        case .ram: return [s.ram/physical*100]
        case .network: return Array(s.rates.prefix(2))
        case .disk: return Array(s.rates.suffix(2))
        case .gpu: return [s.gpu]
        case .storage: return [100*(1-s.free/s.capacity)]
        }
    }
}
func decimal(_ v: Double) -> String { String(format:"%.1f",v) }
func percent(_ v: Double) -> String { v.isFinite ? decimal(v)+"%" : "—" }
func memory(_ v: Double) -> String { decimal(v/1073741824)+" GB" }
func space(_ v: Double) -> String { decimal(v/1e9)+" GB" }
func speed(_ v: Double) -> String {
    guard v.isFinite else { return "—" }
    if v<1000 { return "\(Int(v)) B/s" }
    if v<1e6 { return decimal(v/1000)+" KB/s" }
    if v<1e9 { return decimal(v/1e6)+" MB/s" }
    return decimal(v/1e9)+" GB/s"
}
extension Reading {
    var pressure: String { [1:"正常",2:"注意",4:"危険"][Int(mem.pressure)] ?? "不明" }
    var thermal: String { [0:"正常",1:"やや高い",2:"高い",3:"危険"][heat.rawValue] ?? "不明" }
    var uptime: String {
        let t = Int(ProcessInfo.processInfo.systemUptime)/60
        return "\(t/1440)日 \(t/60%24)時間 \(t%60)分"
    }
}
