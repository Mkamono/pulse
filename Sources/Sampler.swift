import Foundation
import IOKit

struct TaskStat: Identifiable {
    let id: Int32, name: String, cpu: Double, ram: Double
}
struct Reading {
    var time = Date(), cores = [Double]()
    var cpu: Double = .nan, gpu: Double = .nan
    var mem = memoryStats()
    var rates = Array(repeating: Double.nan, count: 4)
    var free = 0.0, capacity = 0.0
    var heat = ProcessInfo.processInfo.thermalState
    var ram: Double { Double(mem.app + mem.wired + mem.compressed) }
}
let physical = Double(ProcessInfo.processInfo.physicalMemory)
let chip: String = {
    var buf = [CChar](repeating:0,count:128), n = buf.count
    return sysctlbyname("machdep.cpu.brand_string",&buf,&n,nil,0) == 0 ? String(cString:buf) : "Mac"
}()

func counters(_ device: String, _ property: String, _ keys: [String]) -> [Double] {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching(device),&iterator)==0 else { return [] }
    defer { IOObjectRelease(iterator) }
    var sums = [Double]()
    while true {
        let entry = IOIteratorNext(iterator)
        if entry == 0 { break }
        defer { IOObjectRelease(entry) }
        guard let stats = IORegistryEntryCreateCFProperty(entry,property as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? [String: NSNumber] else { continue }
        let values = keys.compactMap { stats[$0]?.doubleValue }
        if values.count == keys.count { sums = sums.isEmpty ? values : zip(sums,values).map(+) }
    }
    return sums
}

typealias TrafficSample = [UInt32: (rx: UInt64, tx: UInt64)]

func networkRates(_ current: TrafficSample, after previous: TrafficSample, seconds: Double) -> [Double] {
    var rx = 0.0, tx = 0.0, matched = false
    for (index, value) in current {
        guard let old = previous[index], value.rx >= old.rx, value.tx >= old.tx else { continue }
        rx += Double(value.rx - old.rx)
        tx += Double(value.tx - old.tx)
        matched = true
    }
    return matched && seconds > 0 ? [rx / seconds, tx / seconds] : [.nan, .nan]
}

// Monitor confines all mutable state to its serial sampling queue.
final class Sampler: @unchecked Sendable {
    private let nanosPerTick: Double = {
        var t = mach_timebase_info_data_t()
        mach_timebase_info(&t)
        return Double(t.numer) / Double(t.denom)
    }()
    func reset() {
        ticks = []; totals = []; network = [:]; previous = [:]; taskTime = 0; volumeTime = -100
    }
    private var network = TrafficSample()
    private var ticks = [UInt32](), totals = [Double]()
    private var last = 0.0, taskTime = 0.0, volumeTime = -100.0
    private var previous = [Int32:UInt64]()
    private var capacity = 0.0, free = 0.0
    private let rows = UnsafeMutablePointer<TaskRow>.allocate(capacity:8192)
    deinit { rows.deallocate() }

    func read(includeTasks: Bool) -> (Reading,[TaskStat]?) {
        let now = ProcessInfo.processInfo.systemUptime
        var s = Reading()
        var cores: natural_t = 0, count: mach_msg_type_number_t = 0
        var data: processor_info_array_t?
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_,host) }
        if host_processor_info(host,PROCESSOR_CPU_LOAD_INFO,&cores,&data,&count)==0, let data {
            let next = UnsafeBufferPointer(start:data,count:Int(count)).map { UInt32(bitPattern:$0) }
            vm_deallocate(mach_task_self_,vm_address_t(UInt(bitPattern:data)),vm_size_t(count)*4)
            if ticks.count == next.count {
                let diff = zip(next,ticks).map { Double($0 &- $1) }
                for i in stride(from:0,to:diff.count,by:4) {
                    let all = diff[i..<(i+4)].reduce(0,+)
                    s.cores.append(all>0 ? 100*(1-diff[i+2]/all) : 0)
                }
                s.cpu = s.cores.reduce(0,+)/Double(cores)
            }
            ticks = next
        } else { ticks = [] }
        s.gpu = counters("AGXAccelerator","PerformanceStatistics",["Device Utilization %"]).first ?? .nan
        let disk = counters("IOBlockStorageDriver","Statistics",["Bytes (Read)","Bytes (Write)"])
        var current = TrafficSample()
        traffic { current[$0] = ($1, $2) }
        if now>last && now-last<8 {
            s.rates.replaceSubrange(0..<2, with: networkRates(current, after:network, seconds:now-last))
            for i in 0..<min(disk.count,totals.count) where disk[i]>=totals[i] {
                s.rates[i+2] = (disk[i]-totals[i])/(now-last)
            }
        }
        network = current
        totals = disk
        last = now
        if now-volumeTime>=30 {
            if let a = try? FileManager.default.attributesOfFileSystem(forPath:"/System/Volumes/Data") {
                capacity = (a[.systemSize] as? NSNumber)?.doubleValue ?? 0
                free = (a[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
            }
            volumeTime = now
        }
        s.capacity = capacity
        s.free = free
        guard includeTasks, now-taskTime>=5.5 else { return (s,nil) }
        var result = [TaskStat](), next = [Int32:UInt64]()
        for i in 0..<Int(processes(rows,8192)) {
            let r = rows[i]
            next[r.pid] = r.cpu
            var cpu = Double.nan
            if let old = previous[r.pid], r.cpu>=old, now-taskTime<14 {
                cpu = Double(r.cpu-old)*nanosPerTick/1e7/(now-taskTime)
            }
            result.append(TaskStat(id:r.pid,name:String(cString:taskName(rows+i)),cpu:cpu,ram:Double(r.resident)))
        }
        previous = next
        taskTime = now
        return (s,result)
    }
}
