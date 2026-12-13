import SwiftUI

struct Detail: View {
    let metric: Metric
    let s: Reading
    let data: [Reading]
    let seconds: Int
    let tasks: [TaskStat]
    let compact: Bool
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
            let points = data.map(metric.values)
            for i in metric.values(s).indices {
                let series = points.map{$0[i]}.filter(\.isFinite)
                let label = metric == .network ? ["受信 ","送信 "][i] : metric == .disk ? ["読込 ","書込 "][i] : ""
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
        Button(action:back) { Label("概要に戻る",systemImage:"chevron.left") }
            .keyboardShortcut("[",modifiers:.command).frame(maxWidth:.infinity,alignment:.leading)
        Card(metric:metric,s:s,samples:data,seconds:seconds,top:[],detail:true)
            .frame(height:metric == .cpu || metric == .ram ? 185 : 280)
        HStack {
            ForEach(stats.indices,id:\.self) { i in
                VStack(alignment:.leading,spacing:5) {
                    Text(stats[i].0).font(.caption).foregroundStyle(.secondary)
                    Text(stats[i].1).font(compact ? .caption : .title3.weight(.medium)).lineLimit(1).minimumScaleFactor(0.65)
                }.frame(maxWidth:.infinity)
            }
        }.padding(12).panel()
        if metric == .cpu {
            LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:compact ? 4 : 8)) {
                ForEach(s.cores.indices,id:\.self) { i in
                    VStack {
                        Text("Core \(i+1)").foregroundStyle(.secondary)
                        Text(percent(s.cores[i]))
                    }.font(.caption).frame(maxWidth:.infinity)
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
