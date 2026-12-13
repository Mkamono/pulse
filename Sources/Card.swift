import SwiftUI

extension View {
    func panel() -> some View {
        self.background(Color(nsColor:.controlBackgroundColor),in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(.primary.opacity(0.08)))
    }
}
struct Card: View {
    let metric: Metric
    let s: Reading
    let samples: [Reading]
    let seconds: Int
    let top: [TaskStat]
    var detail = false
    var perCore = false
    var focus: Int? = nil
    @ViewState private var hover = false
    var note: String {
        switch metric {
        case .cpu: return "\(ProcessInfo.processInfo.activeProcessorCount) コア"
        case .ram: return "プレッシャー  "+s.pressure
        case .network: return "en 系  ·  合計"
        case .disk: return "全ドライブ"
        case .gpu: return "熱状態  "+s.thermal
        case .storage: return "起動ディスク"
        }
    }
    var summary: String {
        switch metric {
        case .cpu:
            if perCore, let focus, s.cores.indices.contains(focus) { return percent(s.cores[focus]) }
            return percent(s.cpu)
        case .ram: return memory(s.ram)
        case .gpu: return percent(s.gpu)
        case .storage: return s.capacity>0 ? space(s.free) : "—"
        default: return ""
        }
    }
    @ViewBuilder var figures: some View {
        if metric.dual {
            HStack(spacing:20) {
                ForEach(0..<2,id:\.self) { i in
                    HStack(alignment:.firstTextBaseline,spacing:6) {
                        Text(metric == .network ? ["↓ 受信","↑ 送信"][i] : ["読込","書込"][i])
                            .font(.callout.weight(.medium)).foregroundStyle(i==0 ? metric.tint : metric.other)
                        Text(speed(metric.values(s)[i])).font(.system(size:detail ? 27 : 20,weight:.semibold))
                    }
                }
            }
        } else {
            HStack(alignment:.firstTextBaseline,spacing:9) {
                Text(summary).font(.system(size:detail ? 32 : 26,weight:.semibold))
                if metric == .ram { Text("/ "+memory(physical)).foregroundStyle(.secondary) }
                if metric == .storage { Text("空き  /  "+space(s.capacity)).foregroundStyle(.secondary) }
                if perCore {
                    Text(focus.map { "Core \($0+1)" } ?? "全体").foregroundStyle(.secondary)
                }
                if metric == .cpu && !s.cores.isEmpty && !detail {
                    Spacer()
                    HStack(alignment:.bottom,spacing:4) {
                        ForEach(s.cores.indices,id:\.self) { i in
                            Capsule().fill(.primary.opacity(0.08)).frame(width:6,height:24)
                                .overlay(alignment:.bottom) { Capsule().fill(metric.tint).frame(height:max(1,s.cores[i]*0.24)) }
                                .help("Core \(i+1)  "+percent(s.cores[i]))
                        }
                    }
                }
            }
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            HStack(spacing:7) {
                Image(systemName:metric.icon).foregroundStyle(metric.tint)
                Text(metric.name).font(.headline)
                Spacer()
                Text(note).font(.callout).foregroundStyle(.secondary)
                if !detail { Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary) }
            }
            figures.frame(minHeight:31)
            if metric == .storage {
                VStack(spacing:10) {
                    ProgressView(value:s.capacity>0 ? max(0,min(1,1-s.free/s.capacity)) : 0).tint(metric.tint)
                    HStack {
                        Text("使用中  "+space(s.capacity-s.free))
                        Spacer()
                        Text(percent(metric.values(s)[0]))
                    }.foregroundStyle(.secondary)
                }.frame(maxHeight:.infinity)
            } else {
                Chart(metric:metric,samples:samples,seconds:seconds,detailed:detail,perCore:perCore,focus:focus)
            }
            if !detail && !top.isEmpty {
                HStack(spacing:12) {
                    ForEach(top) { row in
                        HStack(spacing:4) {
                            Text(row.name).foregroundStyle(.secondary).truncationMode(.tail)
                            Text(metric == .cpu ? percent(row.cpu) : memory(row.ram)).fixedSize()
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }
                }.font(.caption)
            } else if metric != .storage {
                HStack {
                    Text("−\(seconds/60)分")
                    Spacer()
                    Text(s.time,style:.time)
                }.font(.caption).foregroundStyle(.secondary)
            }
        }.lineLimit(1).minimumScaleFactor(0.75).padding(16)
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).panel()
        .overlay(RoundedRectangle(cornerRadius:15).stroke(metric.tint.opacity(hover && !detail ? 0.65 : 0)))
        .onHover { hover = $0 }
    }
}
