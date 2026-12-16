import SwiftUI

@main struct Pulse: App {
    @StateObject var monitor = Monitor()
    var body: some Scene {
        Window("Pulse",id:"pulse") {
            Dashboard(m:monitor)
                .background(Visibility(m:monitor))
                .frame(minWidth:440,maxWidth:.infinity,minHeight:360,maxHeight:.infinity)
        }.defaultSize(width:1130,height:740)
        .windowStyle(.titleBar)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing:.newItem) {} }
    }
}

struct Visibility: NSViewRepresentable {
    let m: Monitor
    final class Observer: NSView {
        weak var monitor: Monitor?
        override func viewDidMoveToWindow() {
            NotificationCenter.default.removeObserver(self)
            if let window {
                NotificationCenter.default.addObserver(self,selector:#selector(changed),name:NSWindow.didChangeOcclusionStateNotification,object:window)
            }
            changed()
        }
        @objc func changed() {
            monitor?.visible = window?.occlusionState.contains(.visible) == true
        }
    }
    func makeNSView(context: Context) -> Observer {
        let view = Observer()
        view.monitor = m
        return view
    }
    func updateNSView(_ nsView: Observer,context: Context) {}
}

struct Dashboard: View {
    @ObservedObject var m: Monitor
    @ViewState var selection: Metric?
    @ViewState var seconds = 60
    @ViewState var sidebar = true
    @ViewState var search = ""
    @AppStorage("dark") var dark = true
    @AppStorage("breakdown") var breakdown = true
    var s: Reading { m.current }
    var samples: [Reading] { Array(m.history.suffix(whileRecent:seconds)) }

    func nav(_ item: Metric?) -> some View {
        Button { selection = item } label: {
            HStack(spacing:10) {
                Image(systemName:item?.icon ?? "square.grid.2x2.fill").frame(width:18)
                Text(item?.name ?? "概要")
                Spacer()
            }.font(.system(size:13,weight:selection == item ? .semibold : .regular))
            .padding(.horizontal,10).frame(height:34)
            .foregroundStyle(selection == item ? Color.accentColor : .primary)
            .background(Color.accentColor.opacity(selection == item ? 0.15 : 0),in:RoundedRectangle(cornerRadius:8))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var rail: some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:7) {
                Image(systemName:"waveform.path.ecg").foregroundStyle(.cyan)
                Text("Pulse").font(.system(size:21,weight:.bold))
            }.padding(.leading,10).padding(.bottom,20)
            nav(nil)
            Divider().padding(.vertical,8)
            ForEach(Metric.allCases) { nav($0) }
            Spacer()
            VStack(alignment:.leading,spacing:6) {
                Toggle("省電力",isOn:$m.slow).toggleStyle(.switch).controlSize(.small)
                    .help("更新間隔を2秒から5秒に変更").padding(.bottom,6)
                Text(chip).font(.headline)
                Text("\(ProcessInfo.processInfo.activeProcessorCount) コア  ·  \(Int(physical/1073741824)) GB")
                Text("稼働  "+s.uptime)
            }.font(.caption).foregroundStyle(.secondary).padding(10)
        }.padding(12).frame(width:174)
        .background(.primary.opacity(0.035))
    }
    func header(_ compact: Bool, _ railAvailable: Bool) -> some View {
        HStack(spacing:13) {
            if railAvailable {
                Button { sidebar.toggle() } label: { Image(systemName:"sidebar.left") }
                .keyboardShortcut("s",modifiers:[.command,.control]).help("サイドバー")
            }
            if !compact { Text(selection?.name ?? "概要").font(.title2.bold()) }
            Circle().fill(m.paused ? .orange : .green).frame(width:7,height:7)
            Spacer()
            Picker("表示期間",selection:$seconds) {
                ForEach([60,300,900],id:\.self) { Text("\($0/60)分").tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width:153)
            if !compact && selection == nil {
                Toggle("プロセス",isOn:$breakdown).toggleStyle(.button)
            }
            Button { m.paused.toggle() } label: {
                Label(m.paused ? "再開" : "一時停止",systemImage:m.paused ? "play.fill" : "pause.fill")
            }.labelStyle(.iconOnly).help(m.paused ? "再開" : "一時停止").keyboardShortcut("p",modifiers:.command)
            if !railAvailable || !sidebar {
                Menu {
                    Toggle("省電力",isOn:$m.slow)
                    if compact && selection == nil { Toggle("プロセス",isOn:$breakdown) }
                } label: { Image(systemName:"ellipsis.circle") }.fixedSize().help("表示と省電力")
            }
            Button { dark.toggle() } label: { Image(systemName:dark ? "sun.max" : "moon") }.help("外観を切り替え")
            Button { WindowSize.toggleFill() } label: {
                Image(systemName:"arrow.up.left.and.arrow.down.right")
            }.keyboardShortcut("0",modifiers:.command).help("画面いっぱいに広げる／元に戻す（⌘0）")
        }.lineLimit(1).fixedSize(horizontal:false,vertical:true)
    }
    func card(_ metric: Metric, _ data:[Reading]) -> some View {
        let top = metric == .cpu ? m.cpuTasks : metric == .ram ? m.ramTasks : []
        return Button { selection = metric } label: {
            Card(metric:metric,s:s,samples:data,seconds:seconds,top:breakdown ? Array(top.prefix(2)) : [])
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    var body: some View {
        let data = samples
        GeometryReader { proxy in
            let railAvailable = proxy.size.width >= 920 && proxy.size.height >= 560
            let width = proxy.size.width - (railAvailable && sidebar ? 175 : 0)
            HStack(spacing:0) {
                if railAvailable && sidebar { rail; Divider() }
                VStack(spacing:13) {
                    header(width < 720,railAvailable)
                    if let selection {
                        let detail = Detail(metric:selection,s:s,data:data,seconds:seconds,tasks:selection == .cpu ? m.cpuTasks : m.ramTasks,compact:width<650,chartHeight:max(280,proxy.size.height*0.45),search:$search) {
                            self.selection = nil
                        }.id(selection)
                        if proxy.size.height < 700 {
                            ScrollView { VStack(spacing:12) { detail }.frame(height:660) }
                        } else { detail }
                    } else if width < 740 {
                        ScrollView {
                            VStack(spacing:12) {
                                ForEach(Metric.allCases) { card($0,data).frame(height:186) }
                            }.padding(1)
                        }
                    } else if proxy.size.height < 550 {
                        ScrollView { VStack(spacing:13) { grid(data) }.frame(height:550).padding(1) }
                    } else { grid(data) }
                }.padding(.horizontal,16).padding(.vertical,12)
            }
        }.monospacedDigit()
        .background(Color(nsColor:.windowBackgroundColor).ignoresSafeArea())
        .preferredColorScheme(dark ? .dark : .light)
        .onChange(of:selection,initial:true) {
            if let selection, selection != .cpu && selection != .ram { search = "" }
            syncTasks()
        }
        .onChange(of:breakdown) { syncTasks() }
    }
    func grid(_ data: [Reading]) -> some View {
        ForEach(0..<3,id:\.self) { i in
            HStack(spacing:13) {
                card(Metric.allCases[i*2],data)
                card(Metric.allCases[i*2+1],data)
            }.frame(maxHeight:.infinity)
        }
    }
    func syncTasks() {
        m.processesEnabled = selection == nil ? breakdown : selection == .cpu || selection == .ram
    }
}

extension Array where Element == Reading {
    func suffix(whileRecent seconds:Int) -> ArraySlice<Element> {
        guard let end = last?.time else { return self[...] }
        var i = count
        while i>0 && end.timeIntervalSince(self[i-1].time)<=Double(seconds) { i -= 1 }
        return self[i...]
    }
}
typealias ViewState<Value> = SwiftUI.State<Value>
