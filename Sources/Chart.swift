import SwiftUI

func coreColor(_ index: Int) -> Color {
    let colors: [Color] = [.blue,.orange,.green,.pink,.cyan,.purple,.yellow,.mint]
    return index < colors.count ? colors[index] : Color(hue:(Double(index)*0.618).truncatingRemainder(dividingBy:1),saturation:0.8,brightness:0.9)
}

struct Chart: View {
    let metric: Metric
    let samples: [Reading]
    let seconds: Int
    var detailed = false
    var perCore = false
    var focus: Int? = nil
    @ViewState private var pointer: CGFloat?

    var body: some View {
        let data = perCore ? samples.map(\.cores) : samples.map(metric.values)
        let columns = perCore ? data.map(\.count).max() ?? 0 : (metric.dual ? 2 : 1)
        let limit = metric.dual ? max(1000,(data.flatMap{$0}.filter(\.isFinite).max() ?? 0)*1.12) : 100
        let end = samples.last?.time ?? Date()
        Canvas { ctx, size in
            let w = size.width, h = size.height-6
            for i in 0...4 {
                let y = 3+h*Double(i)/4
                var line = Path()
                line.move(to:CGPoint(x:0,y:y))
                line.addLine(to:CGPoint(x:w,y:y))
                ctx.stroke(line,with:.color(.primary.opacity(0.09)),lineWidth:0.75)
            }
            func x(_ i: Int) -> Double { w*(1-samples[i].time.distance(to:end)/Double(seconds)) }
            for column in 0..<columns {
                let dimmed = perCore && focus != nil && focus != column
                let base = perCore ? coreColor(column) : (column==0 ? metric.tint : metric.other)
                let color = base.opacity(dimmed ? 0.16 : 1)
                var line = Path(), first: CGPoint?, last: CGPoint?
                func drawSegment() {
                    guard let first, let last else { return }
                    if !perCore {
                        var area = line
                        area.addLine(to:CGPoint(x:last.x,y:h+3))
                        area.addLine(to:CGPoint(x:first.x,y:h+3))
                        area.closeSubpath()
                        ctx.fill(area,with:.linearGradient(Gradient(colors:[color.opacity(0.33),color.opacity(0.02)]),startPoint:CGPoint(x:0,y:0),endPoint:CGPoint(x:0,y:h)))
                    }
                    ctx.stroke(line,with:.color(color),style:StrokeStyle(lineWidth:perCore && focus == column ? 2.8 : 1.8,lineJoin:.round))
                    ctx.fill(Path(ellipseIn:CGRect(x:last.x-2.5,y:last.y-2.5,width:5,height:5)),with:.color(color))
                }
                for i in data.indices {
                    let v = data[i].indices.contains(column) ? data[i][column] : Double.nan
                    if !v.isFinite || (i>0 && samples[i].time.timeIntervalSince(samples[i-1].time)>7) {
                        drawSegment()
                        first = nil; last = nil; line = Path()
                    }
                    guard v.isFinite else { continue }
                    let pt = CGPoint(x:x(i),y:3+h*(1-min(1,max(0,v/limit))))
                    if first == nil { first = pt; line.move(to:pt) } else { line.addLine(to:pt) }
                    last = pt
                }
                drawSegment()
            }
            if let pointer, let i = data.indices.min(by:{ abs(x($0)-pointer)<abs(x($1)-pointer) }), abs(x(i)-pointer)<max(8,3*w/Double(seconds)) {
                let value: String
                if perCore, let focus, data[i].indices.contains(focus) {
                    value = "Core \(focus+1)  "+percent(data[i][focus])
                } else if perCore {
                    value = "全体  "+percent(samples[i].cpu)
                } else {
                    value = data[i].map(metric.dual ? speed : percent).joined(separator:"  /  ")
                }
                let label = samples[i].time.formatted(date:.omitted,time:.standard)+"   "+value
                ctx.fill(Path(CGRect(x:x(i),y:0,width:1,height:h)),with:.color(.secondary))
                let text = ctx.resolve(Text(label).font(.caption.monospacedDigit()).foregroundColor(.white))
                let width = text.measure(in:size).width+16
                let box = CGRect(x:min(w-width,max(0,x(i)-width/2)),y:0,width:width,height:22)
                ctx.fill(Path(roundedRect:box,cornerRadius:6),with:.color(.black.opacity(0.84)))
                ctx.draw(text,at:CGPoint(x:box.midX,y:11))
            } else if detailed || metric.dual {
                ctx.draw(Text(metric.dual ? speed(limit) : "100%").font(.caption2).foregroundColor(.secondary),at:CGPoint(x:1,y:5),anchor:.topLeading)
            }
        }
        .onContinuousHover { event in
            switch event {
            case .active(let p): pointer = p.x
            case .ended: pointer = nil
            }
        }
    }
}
