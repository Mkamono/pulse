import SwiftUI

struct Detail: View {
    let metric: Metric
    let s: Reading
    let data: [Reading]
    let seconds: Int
    let tasks: [TaskStat]
    let compact: Bool
    let chartHeight: CGFloat
    @AppStorage("coreLines") var coreLines = true
    @ViewState var pinned: Int?
    @ViewState var hover: Int?
    var perCore: Bool { metric == .cpu && coreLines }
    var focus: Int? { perCore ? pinned ?? hover : nil }
    @Binding var search: String
    let back: ()->Void

    var stats: [(String,String)] {
        switch metric {
        case .ram:
            return [("アプリ概算",memory(Double(s.mem.app))),("確保済み",memory(Double(s.mem.wired))),("圧縮",memory(Double(s.mem.compressed))),("スワップ",memory(Double(s.mem.swap)))]
        case .storage:
            return [("容量",space(s.capacity)),("使用中",space(s.capacity-s.free)),("空き",space(s.free))]
        default:
            var list = [(String,String)]()
            let points = data.map { sample -> [Double] in
                if let focus { return [sample.cores.indices.contains(focus) ? sample.cores[focus] : .nan] }
                return metric.values(sample)
            }
            for i in metric.values(s).indices {
                let series = points.map{$0[i]}.filter(\.isFinite)
                let label = focus.map { "Core \($0+1) " } ?? (metric == .network ? ["受信 ","送信 "][i] : metric == .disk ? ["読込 ","書込 "][i] : "")
                let format = metric.dual ? speed : percent
                list.append((label+"平均",format(series.reduce(0,+)/Double(series.count))))
                list.append((label+"最大",format(series.max() ?? .nan)))
            }
            return list
        }
    }
    var blurb: String {
        switch metric {
        case .network: return "有効な en 系インターフェースの合計です。VPN の仮想インターフェースは集計から除外します。"
        case .disk: return "接続中のブロックストレージ全体で実際に読み書きしたバイト数を集計します。"
        case .storage: return "起動ディスクのデータボリュームを30秒ごとに確認します。パージ可能領域は空きに含めません。"
        case .gpu: return "GPU 使用率は Apple GPU ドライバの値です。熱状態は macOS が報告するシステム全体の状態です。"
        default: return ""
        }
    }
    var table: some View {
        let filtered = search.isEmpty ? tasks : tasks.filter { $0.name.localizedCaseInsensitiveContains(search) || String($0.id).contains(search) }
        return VStack(spacing:8) {
            HStack {
                Text("プロセス").font(.headline)
                if !compact { Text(metric == .cpu ? "1コア = 100%" : "常駐メモリ（RSS）").foregroundStyle(.secondary) }
                Spacer()
                TextField("名前・PID で検索",text:$search).textFieldStyle(.roundedBorder).frame(width:190)
            }
            Divider()
            if filtered.isEmpty {
                Text(tasks.isEmpty ? "計測中…" : "該当するプロセスはありません").foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(spacing:0) {
                    ForEach(filtered) { row in
                        HStack {
                            Text(String(row.id)).foregroundStyle(.secondary).frame(width:60,alignment:.leading)
                            Text(row.name).lineLimit(1)
                            Spacer()
                            if !compact { ProgressView(value:min(1,metric == .cpu ? row.cpu/100 : row.ram/physical)).tint(metric.tint).frame(width:150) }
                            Text(metric == .cpu ? percent(row.cpu) : String(format:"%.1f MB",row.ram/1048576)).frame(width:105,alignment:.trailing)
                        }.frame(height:28)
                    }
                }
            }
        }.padding(15).panel()
    }
    var body: some View {
        HStack {
            Button(action:back) { Label("概要に戻る",systemImage:"chevron.left") }
                .keyboardShortcut("[",modifiers:.command)
            Spacer()
            if metric == .cpu {
                Picker("CPU 表示",selection:$coreLines) {
                    Text("合計").tag(false)
                    Text("コア別").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:150)
            }
        }
        Card(metric:metric,s:s,samples:data,seconds:seconds,top:[],detail:true,perCore:perCore,focus:focus)
            .frame(height:chartHeight)
        let summary = stats
        HStack {
            ForEach(summary.indices,id:\.self) { i in
                VStack(alignment:.leading,spacing:5) {
                    Text(summary[i].0).font(.caption).foregroundStyle(.secondary)
                    Text(summary[i].1).font(compact ? .caption : .title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
                }.frame(maxWidth:.infinity)
            }
        }.padding(12).panel()
        if metric == .cpu {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:compact ? 4 : 8)) {
                ForEach(s.cores.indices,id:\.self) { i in
                    Button {
                        coreLines = true
                        pinned = pinned == i ? nil : i
                    } label: {
                        VStack(spacing:3) {
                            HStack(spacing:4) {
                                Circle().fill(coreColor(i)).frame(width:7,height:7)
                                Text("Core \(i+1)")
                            }
                            Text(percent(s.cores[i]))
                        }.font(.caption).frame(maxWidth:.infinity).padding(.vertical,4)
                        .background(coreColor(i).opacity(focus == i ? 0.22 : 0),in:RoundedRectangle(cornerRadius:6))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .onHover { inside in hover = inside ? i : nil }
                    .help("クリックで強調を固定・解除")
                }
            }
        }
        if metric == .cpu || metric == .ram { table }
        else {
            Text(blurb).foregroundStyle(.secondary).frame(maxWidth:.infinity,alignment:.leading)
            Spacer()
        }
    }
}
