import Foundation
let sampler = Sampler()
let (first, tasks) = sampler.read(includeTasks:true)
precondition(first.cpu.isNaN && first.rates.allSatisfy(\.isNaN))
precondition(first.ram>0 && first.capacity>0 && first.free<=first.capacity)
precondition(tasks?.contains { $0.id == getpid() && !$0.name.isEmpty } == true)
precondition(Set(tasks!.map(\.id)).count == tasks!.count)
Thread.sleep(forTimeInterval:0.3)
let (next, skipped) = sampler.read(includeTasks:false)
precondition(skipped == nil)
precondition((0...100).contains(next.cpu) && !next.cores.isEmpty)
precondition(next.cores.allSatisfy { (0...100).contains($0) })
precondition(next.rates.allSatisfy { $0.isNaN || $0>=0 })
sampler.reset()
let reset = sampler.read(includeTasks:true).0
precondition(reset.cpu.isNaN && reset.rates.allSatisfy(\.isNaN))
print("Sampling and resume checks passed")

let wifi: TrafficSample = [1:(100,200)]
let dock: TrafficSample = [1:(110,220),2:(9999999,800000)]
precondition(networkRates(dock, after:wifi, seconds:2) == [5,10])
precondition(networkRates([1:(120,230)], after:dock, seconds:2) == [5,5])
precondition(networkRates([2:(1,1)], after:dock, seconds:2).allSatisfy(\.isNaN))
precondition(networkRates([3:(999,999)], after:wifi, seconds:2).allSatisfy(\.isNaN))
