import AppKit
typealias R = NSRect
typealias C = NSColor
typealias P = NSBezierPath
let texture = NSImage(contentsOf:Bundle.main.url(forResource:"Paper",withExtension:"png")!)!
func mono(_ size:CGFloat,_ bold:Bool = false)->NSFont {
    NSFont(name:bold ? "Menlo-Bold":"Menlo",size:size) ?? .monospacedSystemFont(ofSize:size,weight:.regular)
}
let typePairs = [("book","宋体 · Georgia"),("modern","苹方 · SF Pro"),("press","宋体 · American Typewriter")]
var bodyStyle:String {
    let saved = prefs.string(forKey:"bodyStyle") ?? (prefs.bool(forKey:"sans") ? "modern":"book")
    return saved == "code" ? "book":saved
}
private let latinRun = try! NSRegularExpression(pattern:"[ -~]+")
func latinFont()->NSFont {
    switch bodyStyle {
    case "modern":return .systemFont(ofSize:14.5,weight:.regular)
    case "press":return NSFont(name:"AmericanTypewriter",size:14) ?? mono(14)
    default:return NSFont(name:"Georgia",size:15) ?? mono(14)
    }
}
func chinese(_ size:CGFloat)->NSFont {
    NSFont(name:bodyStyle == "modern" ? "PingFangSC-Regular":"STSongti-SC-Regular",size:size) ?? .systemFont(ofSize:size)
}
func line(_ points:[NSPoint],_ c:C,_ w:CGFloat) {
    let p = P();p.move(to:points[0]); for a in points.dropFirst(){p.line(to:a)}
    p.lineWidth = w;p.lineCapStyle = .round;c.setStroke();p.stroke()
}
func paper(_ b:R,_ dark:Bool) {
    let p = P()
    let w = b.width,h = b.height
    func pt(_ x:CGFloat,_ y:CGFloat)->NSPoint {NSPoint(x:b.minX+x,y:b.minY+y)}
    p.move(to:pt(0,6))
    for i in 1...50 {p.line(to:pt(CGFloat(i)*w/50,i%2 == 0 ? 6:0))}
    p.line(to:pt(w,h-36))
    p.line(to:pt(w-30,h-5))
    for i in stride(from:44,through:0,by:-1){p.line(to:pt(CGFloat(i)*w/50,i%2 == 0 ? h-5:h))}
    p.close()
    for (dy,blur,alpha) in [(10.0,15.0,0.29),(2.0,3.0,0.24)] {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow();s.shadowOffset = NSSize(width:2,height: -dy);s.shadowBlurRadius = blur;s.shadowColor = C.black.withAlphaComponent(alpha);s.set()
        (dark ? C.darkGray:C.white).setFill();p.fill()
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.saveGraphicsState();p.addClip()
    func slice(_ y:CGFloat,_ height:CGFloat,_ sy:CGFloat,_ sh:CGFloat){
        texture.draw(in:R(x:b.minX,y:b.minY+y,width:w,height:height),from:R(x:dark ? 835:135,y:1024-sy-sh,width:565,height:sh),operation:.copy,fraction:1,respectFlipped:true,hints:nil)
    }
    slice(0,68,80,113);slice(67,h-145,191,629);slice(h-79,79,710,130)
    let fold = P()
    fold.move(to:pt(w,h-36))
    fold.curve(to:pt(w-30,h-5),controlPoint1:pt(w-12,h-23),controlPoint2:pt(w-21,h-14))
    fold.curve(to:pt(w-29,h-34),controlPoint1:pt(w-27,h-15),controlPoint2:pt(w-28,h-26))
    fold.curve(to:pt(w,h-36),controlPoint1:pt(w-20,h-34),controlPoint2:pt(w-9,h-33))
    fold.close()
    NSGraphicsContext.saveGraphicsState()
    let shade = NSShadow()
    shade.shadowColor = C.black.withAlphaComponent(0.32)
    shade.shadowOffset = NSSize(width:-1,height:1)
    shade.shadowBlurRadius = 3
    shade.set()
    (dark ? C.darkGray:C.white).setFill();fold.fill()
    NSGraphicsContext.restoreGraphicsState()
    let tones:[C] = dark ? [C(white:0.48,alpha:1),C(white:0.24,alpha:1)] : [C(red:1,green:0.97,blue:0.92,alpha:1),C(red:0.76,green:0.69,blue:0.62,alpha:1)]
    NSGradient(colors:tones)?.draw(in:fold,angle:45)
    C.white.withAlphaComponent(dark ? 0.44:0.65).setStroke();p.lineWidth = 1;p.stroke()
    NSGraphicsContext.restoreGraphicsState()
}
extension Receipt {
    var dark:Bool {
        switch prefs.string(forKey:"theme") {
        case "dark":return true
        case "light":return false
        default:return effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua
        }
    }
    var ink:C {dark ? C(red:0.97,green:0.91,blue:0.82,alpha:1):C(white:0.13,alpha:1)}
    var red:C {C(red:dark ? 1:0.77,green:dark ? 0.48:0.25,blue:0.15,alpha:1)}
    func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ font:NSFont,_ color:C? = nil,center:Bool = false){
        let a = NSAttributedString(string:text,attributes:[.font:font,.foregroundColor:(color ?? ink).withAlphaComponent((color ?? ink).alphaComponent*0.91)])
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.setBlendMode(dark ? .screen:.multiply)
        // Keep the parent opacity when layout rows fade.
        defer {NSGraphicsContext.restoreGraphicsState()}
        a.draw(at:NSPoint(x:x-(center ? a.size().width/2:0),y:y-a.size().height/2))
    }
    func title(_ text:String,_ color:C) -> NSAttributedString {
        let a = NSMutableAttributedString(string:text,attributes:[.font:chinese(15),.foregroundColor:color])
        let ns = text as NSString
        for m in latinRun.matches(in:text,range:NSRange(location:0,length:a.length)){
            a.addAttribute(.font,value:latinFont(),range:m.range)
            let lo = m.range.location,hi = NSMaxRange(m.range)
            if lo>0 && ns.character(at:lo) != 32 {a.addAttribute(.kern,value:1.8,range:NSRange(location:lo-1,length:1))}
            if hi<a.length && ns.character(at:hi-1) != 32 {a.addAttribute(.kern,value:1.8,range:NSRange(location:hi-1,length:1))}
        }
        return a
    }
    func drawSheet(){
        let rows = shown
        let completed = rows.filter{$0.done}.count
        if folded && atTop {drawTopTab(completed:completed);return}
        if folded {
            let edge = P()
            edge.move(to:.init(x:0,y:7))
            for n in 1...8 {edge.line(to:.init(x:CGFloat(n)*4.25,y:n%2 == 0 ? 7:4))}
            for n in 1...16 {edge.line(to:.init(x:side<0 && n%2 == 1 ? 31:34,y:7+CGFloat(n)*4))}
            for n in (0..<8).reversed(){edge.line(to:.init(x:CGFloat(n)*4.25,y:n%2 == 0 ? 71:74))}
            for n in (0..<16).reversed(){edge.line(to:.init(x:side>0 && n%2 == 1 ? 3:0,y:7+CGFloat(n)*4))}
            edge.close()
            NSGraphicsContext.saveGraphicsState();edge.addClip()
            texture.draw(in:bounds,from:R(x:dark ? 873:163,y:710,width:67,height:158),operation:.copy,fraction:1,respectFlipped:true,hints:nil)
            C.white.withAlphaComponent(0.45).setStroke();edge.stroke()
            NSGraphicsContext.restoreGraphicsState()
            label(unread ? "✦":"✓",17,26,.systemFont(ofSize:21,weight:.bold),red,center:true)
            label(String(format:"%02d",rows.count-completed),17,53,mono(15,true),center:true)
            return
        }
        let b = sheet
        paper(b,dark)
        if editing == nil {
            for left in [true,false] where side == 0 || atTop || left == (side>0) {
                let x = left ? b.minX+11:b.maxX-11
                for d in [0.0,4.0,8.0] {
                    line([NSPoint(x:x,y:b.maxY-46-d),NSPoint(x:x+(left ? 5:-5),y:b.maxY-46-d)],ink.withAlphaComponent(scaling ? 0.85:0.43),1.4)
                }
            }
        }
        let x = b.minX,y = b.minY,c = b.midX,end = b.maxX
        for i in -1...1 {
            for j in [0,6] {ink.setFill(); P(ovalIn:R(x:c+CGFloat(i*7)-2,y:y+20+CGFloat(j),width:4,height:4)).fill()}
        }
        label("•••",end-32,y+24,mono(14),center:true)
        label("TICK TAPE",c,y+57,NSFont(name:"SpecialElite-Regular",size:24) ?? mono(22,true),center:true)
        let date = Date(), f = DateFormatter();f.locale = Locale(identifier:"en_US_POSIX")
        let printer = NSFont(name:"AmericanTypewriter",size:13) ?? mono(13)
        let secondary = ink.withAlphaComponent(0.82)
        let meta = headerOpacity
        if meta > 0 {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setAlpha(meta)
            f.dateFormat = "DDD"
            label("DAILY RECEIPT",x+28,y+87,mono(11),secondary)
            label("No. "+f.string(from:date),end-77,y+87,mono(11),secondary)
            NSGraphicsContext.restoreGraphicsState()
        }
        if columns > 0.8 {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setAlpha(columnOpacity)
            label("ITEM",x+60,y+125,mono(11),secondary)
            label("TIME",end-72,y+125,mono(11),secondary)
            NSGraphicsContext.restoreGraphicsState()
        }
        let dateY = y + dateOffset
        f.dateFormat = "yyyy-MM-dd"
        label("Date: "+f.string(from:date),x+28,dateY,printer)
        f.dateFormat = "EEE";label(f.string(from:date).uppercased()+".",end-65,dateY,mono(15,true),red)
        for yy in [y+105,top-10,addY+30] {
            NSGraphicsContext.saveGraphicsState()
            defer {NSGraphicsContext.restoreGraphicsState()}
            if yy == y+105 {NSGraphicsContext.current?.cgContext.setAlpha(meta+columnOpacity)}
            for i in 0..<25 {let xx = x+24+CGFloat(i)*(b.width-53)/24;line([.init(x:xx,y:yy),.init(x:xx+5,y:yy)],ink,1.6)}
        }
        NSGraphicsContext.saveGraphicsState();viewport.clip()
        // Mask only the moving editor strip, leaving rows visible on both sides.
        if let j = editing,j < rows.count {
            let mask = P(rect:viewport)
            mask.appendRect(R(x:x+10,y:actionRect.midY-16,width:b.width-26,height:32))
            mask.windingRule = .evenOdd
            mask.addClip()
        }
        for (i,t) in rows.enumerated() {
            let r = rect(i)
            if !viewport.intersects(r) || editing == i {continue}
            NSGraphicsContext.saveGraphicsState()
            defer {NSGraphicsContext.restoreGraphicsState()}
            if let m = motion,m.index == i {
                guard r.height > 2,m.opacity > 0 else {continue}
                r.clip()
                let ctx = NSGraphicsContext.current!.cgContext
                ctx.setAlpha(m.opacity)
                ctx.translateBy(x:(m.adding ? 0:-14)*(1-m.opacity),y:m.adding ? 6*(1-m.opacity):0)
            }
            let mid = r.midY
            let color = t.done ? ink.withAlphaComponent(0.62):ink
            if duplicate == i || highlights.contains(t.id) {
                red.withAlphaComponent(0.10).setFill();r.insetBy(dx:12,dy:1).fill()
                red.setFill();R(x:x+13,y:r.minY+2,width:2,height:r.height-4).fill()
            }
            if drafts[t.id] != nil {
                label("✎",x+20,mid,NSFont.systemFont(ofSize:13),red,center:true)
            } else if t.sourceKey != nil {
                let star = P()
                for k in 0..<8 {
                    let angle = Double(k)*Double.pi/4
                    let radius:CGFloat = k%2 == 0 ? 6.5:2.6
                    let point = NSPoint(x:x+20+radius*cos(angle),y:mid+radius*sin(angle))
                    if k == 0 {star.move(to:point)} else {star.line(to:point)}
                }
                star.close();red.setFill();star.fill()
            }
            if hover == i || drag == i {ink.withAlphaComponent(0.065).setFill();P(roundedRect:r.insetBy(dx:12,dy:1),xRadius:6,yRadius:6).fill()}
            let box = P(roundedRect:R(x:x+32,y:mid-8,width:16,height:16),xRadius:3,yRadius:3)
            ink.setStroke();box.lineWidth = 1.6;box.stroke()
            if t.done && marks[t.id] == nil {line([.init(x:x+35,y:mid),.init(x:x+40,y:mid+5),.init(x:x+52,y:mid-10)],red,2.7)}
            func printRuns(_ runs:[(NSAttributedString,R)],_ dy:CGFloat,_ opacity:CGFloat){
                NSGraphicsContext.saveGraphicsState()
                defer {NSGraphicsContext.restoreGraphicsState()}
                if opacity < 1 {r.clip()}
                NSGraphicsContext.current?.cgContext.translateBy(x:0,y:dy)
                for (part,run) in runs {
                    NSGraphicsContext.saveGraphicsState()
                    NSGraphicsContext.current?.cgContext.setBlendMode(dark ? .screen:.multiply)
                    if motion?.index != i {NSGraphicsContext.current?.cgContext.setAlpha(0.93*opacity)}
                    part.draw(at:.init(x:run.minX,y:run.midY-part.size().height/2))
                    NSGraphicsContext.restoreGraphicsState()
                    if t.done && marks[t.id] == nil {
                        line([.init(x:run.minX,y:run.midY),.init(x:run.maxX,y:run.midY)],color.withAlphaComponent(color.alphaComponent*opacity),1.2)
                    }
                }
            }
            if let pair = dials[t.id],rollProgress < 1 {
                drawDial(pair,row:r,done:t.done,color:color)
            } else {printRuns(fragments(t,r,color),0,1)}
            printTime(t,end-87,mid,color)
            if hover == i && editing == nil {
                let hit = deleteRect(r)
                for d in [-4.0,4.0] {
                    line([.init(x:hit.midX-4,y:mid-d),.init(x:hit.midX+4,y:mid+d)],red,1.5)
                }
            }
        }
        drawScrollIndicator()
        if let k = drop {let y = rect(k).minY;line([.init(x:x+21,y:y),.init(x:end-21,y:y)],red,2)}
        NSGraphicsContext.restoreGraphicsState()
        if let i = editing {
            let mid = name.frame.minY+10
            if lift>0 {drawFloatingPaper(mid)}
            if i < rows.count && mid < viewport.maxY-16 {
                label(drafts[nil] == nil ? "+  添加待办":"✎  继续草稿",x+35,addY,chinese(14),secondary)
            }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setAlpha(name.alphaValue)
            let u = min(1,max(0,(CACurrentMediaTime()-(inputStart ?? 0))/inputDuration))
            if i == rows.count {
                let ease = u*u*(3-2*u)
                let y = mid+13
                let right = x+57+(end-x-80)*(1-pow(1-u,3))
                red.withAlphaComponent(0.06*ease).setFill()
                P(roundedRect:R(x:x+51,y:mid-11-4*ease,width:b.width-68,height:22+8*ease),xRadius:6,yRadius:6).fill()
                line([.init(x:x+57,y:y),.init(x:right,y:y)],red.withAlphaComponent(0.55*ease),1)
            } else {
            let progress = 1-pow(1-u,3)
            NSGraphicsContext.saveGraphicsState()
            R(x:x+50+(i == rows.count ? 0:110*(1-progress)),y:mid-16,width:(b.width-67)*progress,height:32).clip()
            (dark ? C.white:C.black).withAlphaComponent(0.055).setFill()
            P(roundedRect:R(x:x+51,y:mid-14,width:b.width-68,height:28),xRadius:5,yRadius:5).fill()
            line([.init(x:x+57,y:mid+13),.init(x:end-23,y:mid+13)],red.withAlphaComponent(0.65),1)
            NSGraphicsContext.restoreGraphicsState()
            }
            label("保存",x+33,mid,chinese(13),red,center:true)
            NSGraphicsContext.restoreGraphicsState()
        } else {label("+",x+35,addY,mono(17));label(drafts[nil] == nil ? "添加待办":"继续草稿",x+60,addY,chinese(15))}
        label("已完成",x+29,addY+55,chinese(17))
        let pct = rows.isEmpty ? 0:Int((100*Double(completed)/Double(rows.count)).rounded())
        let phase = updateStats([String(format:"%02d / %02d",completed,rows.count),
                                 String(format:"%02d",rows.count-completed),"\(pct)%"])
        drawCount(0,addY+55,phase)
        for (index,caption) in ["Remaining","Progress"].enumerated() where statsOpacity > 0 {
            NSGraphicsContext.saveGraphicsState()
            defer {NSGraphicsContext.restoreGraphicsState()}
            NSGraphicsContext.current?.cgContext.setAlpha(statsOpacity)
            let baseline = b.maxY-148+CGFloat(index)*22
            label(caption,x+30,baseline,printer,secondary)
            drawCount(index+1,baseline,phase)
        }
        if editing != nil,let k = duplicate,rows.indices.contains(k) {
            let t = rows[k].text
            label("相似待办 · "+String(t.prefix(9))+(t.count>9 ? "…":""),c,b.maxY-94,chinese(12),red,center:true)
        } else {
            drawFooter()
        }
        var code = 73
        for ch in day(date).utf8 {code = (code*31+Int(ch))%65521}
        var pos = c-82
        for _ in 0..<56 {
            code = (code*251+17)%65521
            let width = CGFloat(1+code%4)*0.65
            ink.withAlphaComponent(0.88).setFill()
            R(x:pos,y:b.maxY-76,width:width,height:24).fill()
            pos += 2.93
        }
        if db.warning.isEmpty && draftWarning.isEmpty {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(dark ? .screen:.multiply)
            label("A little receipt for your day.",c,b.maxY-33,NSFont(name:"1942report",size:10.5) ?? mono(11),ink.withAlphaComponent(dark ? 0.92:0.88),center:true)
            NSGraphicsContext.restoreGraphicsState()
        }
        if !db.warning.isEmpty || !draftWarning.isEmpty {label(draftWarning.isEmpty ? db.warning:draftWarning,c,b.maxY-21,.systemFont(ofSize:11),red,center:true)}
    }
}

extension Receipt {
    // One set of fragments for printing and both the moving and final strokes.
    func fragments(_ t:TaskRow,_ row:R,_ color:C)->[(NSAttributedString,R)] {
        let text = title(t.text,color)
        let setter = CTTypesetterCreateWithAttributedString(text as CFAttributedString)
        let width = textWidth(t)
        var lines = [NSAttributedString](),pos = 0
        while pos<text.length && lines.count<2 {
            let length = CTTypesetterSuggestLineBreak(setter,pos,width)
            if length <= 0 {break}
            let truncated = lines.count == 1 && pos+length<text.length
            let n = truncated ? CTTypesetterSuggestClusterBreak(setter,pos,width-17):length
            let part = NSMutableAttributedString(attributedString:text.attributedSubstring(from:NSRange(location:pos,length:n)))
            while part.length>0 && part.string.last?.isWhitespace == true {
                part.deleteCharacters(in:(part.string as NSString).rangeOfComposedCharacterSequence(at:part.length-1))
            }
            if truncated {part.append(title("…",color))}
            lines.append(part);pos += length
        }
        return lines.enumerated().map{ i,a in
            let mid = row.midY + (CGFloat(i)-CGFloat(lines.count-1)/2)*23
            return (a,R(x:row.minX+60,y:mid-10,width:min(width,a.size().width),height:20))
        }
    }
}

extension Receipt {
    func drawFloatingPaper(_ mid:CGFloat){
        let card = R(x:sheet.minX+10,y:mid-18,width:sheet.width-20,height:36)
        let shape = P(roundedRect:card,xRadius:6,yRadius:6)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = C.black.withAlphaComponent((dark ? 0.46:0.23)*lift)
        shadow.shadowBlurRadius = 7*lift
        shadow.shadowOffset = .init(width:0,height:-3*lift)
        shadow.set()
        (dark ? C.darkGray:C.white).withAlphaComponent(lift).setFill()
        shape.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        texture.draw(in:card,from:R(x:dark ? 854:154,y:492,width:527,height:68),
                     operation:.sourceOver,fraction:lift,respectFlipped:true,hints:nil)
        NSGraphicsContext.restoreGraphicsState()
    }
}

extension Receipt {
    func drawFooter(){
        let r = undoRect
        func printLine(_ action:FooterAction?,_ dy:CGFloat,_ opacity:CGFloat){
            guard opacity>0 else{return}
            if let action {
                let text = action == .undo ? "已删除   ·   撤销 ↶":"已恢复   ·   重做 ↷"
                label(text,r.midX,r.midY+dy,chinese(14),red.withAlphaComponent(opacity),center:true)
            } else {
                label("One at a time.",r.midX,r.midY+dy,NSFont(name:"Georgia-Italic",size:17) ?? mono(16),ink.withAlphaComponent(opacity),center:true)
            }
        }
        guard let start = footerStart else {printLine(footerAction,0,1);return}
        let u = min(1,max(0,(CACurrentMediaTime()-start)/0.28))
        let progress = u*u*(3-2*u)
        let shift:CGFloat = footerFrom == .redo ? -12:12
        NSGraphicsContext.saveGraphicsState()
        r.clip()
        printLine(footerFrom,-shift*progress,max(0,1-progress*1.45))
        printLine(footerAction,shift*(1-progress),max(0,1-(1-progress)*1.45))
        NSGraphicsContext.restoreGraphicsState()
    }
}
