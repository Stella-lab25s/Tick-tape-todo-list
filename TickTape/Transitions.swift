import AppKit
import QuartzCore

extension Receipt {
    func cancelChange(){
        changeTimer?.invalidate()
        changeTimer = nil
        dials.removeAll()
        if rollProgress < 1 {
            oldRuns.removeAll()
            rollProgress = 1
            heights = shown.map(rowHeight)
        }
    }
    func animateChange(_ duration:Double, _ step:@escaping (Receipt,CGFloat)->Void) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {step(self,1);return}
        let start = CACurrentMediaTime()
        let timer = Timer(timeInterval:1/60,repeats:true){[weak self] timer in
            guard let v = self else {timer.invalidate();return}
            let p = min(1,(CACurrentMediaTime()-start)/duration)
            if p == 1 {timer.invalidate();v.changeTimer = nil}
            step(v,p*p*(3-2*p))
        }
        changeTimer = timer
        RunLoop.main.add(timer,forMode:.common)
    }
    func changeSize(_ width:CGFloat){
        cancelChange()
        let from = paperWidth
        customHeight = 0
        animateChange(0.34){v,p in
            v.paperWidth = from+(width-from)*p
            v.resize()
            if p == 1 {v.storeSize();v.checkExit()}
        }
    }
    func rollFont(_ key:String){
        guard key != bodyStyle else{return}
        cancelChange()
        for (i,t) in shown.enumerated() {
            let r = rect(i)
            if r.minY >= viewport.maxY {break}
            if viewport.intersects(r) {
                oldRuns[t.id] = fragments(t,r,t.done ? ink.withAlphaComponent(0.62):ink).map{($0.0,$0.1.offsetBy(dx:0,dy:-r.midY))}
            }
        }
        rollDirection = (typePairs.firstIndex{$0.0 == key} ?? 0) >= (typePairs.firstIndex{$0.0 == bodyStyle} ?? 0) ? 1 : -1
        prefs.set(key,forKey:"bodyStyle")
        rollProgress = 0
        let before = heights
        let after = shown.map(rowHeight)
        for (i,t) in shown.enumerated() where oldRuns[t.id] != nil {
            let fresh = fragments(t,rect(i),t.done ? ink.withAlphaComponent(0.62):ink)
            if let old = oldRuns[t.id] {
                dials[t.id] = (DialGlyph.split(old,mid:0),DialGlyph.split(fresh,mid:rect(i).midY))
            }
        }
        oldRuns.removeAll()
        animateChange(0.32){v,p in
            v.rollProgress = p
            if before.count == after.count && v.heights.count == after.count {
                v.heights = zip(before,after).map{$0+($1-$0)*p}
            }
            if before != after {v.resize()} else {v.setNeedsDisplay(v.viewport)}
            if p == 1 {v.oldRuns.removeAll();v.dials.removeAll();v.checkExit()}
        }
    }
    func settle(_ target:R,in area:R,duration:Double){
        guard let w = window else{return}
        cancelChange()
        let from = w.frame
        side = 0
        prefs.set(0,forKey:"side")
        placementArea = area
        resize(target,measureOnly:true)
        let dest = measuredFrame
        placementArea = nil
        guard dest != from else {placeReceipt(target,in:area,snap:false);return}
        animateChange(duration){v,p in
            v.placementArea = area
            let f = R(x:round(from.minX+(dest.minX-from.minX)*p),y:round(from.minY+(dest.minY-from.minY)*p),
                      width:round(from.width+(dest.width-from.width)*p),height:round(from.height+(dest.height-from.height)*p))
            if v.window?.frame != f {
                if v.window?.frame.size == f.size {
                    v.window?.setFrameOrigin(f.origin)
                    v.repositionNotice()
                } else {v.applyFrame(f)}
            }
            v.followEditor()
            v.placementArea = nil
            if p == 1 {v.resize(dest);v.remember()}
        }
    }
}

struct DialGlyph {
    let text:NSAttributedString
    let x:CGFloat, y:CGFloat
    let font:NSFont
    static func split(_ lines:[(NSAttributedString,R)],mid:CGFloat)->[DialGlyph] {
        var result = [DialGlyph]()
        for (part,r) in lines {
            let line = CTLineCreateWithAttributedString(part)
            part.string.enumerateSubstrings(in:part.string.startIndex...,options:.byComposedCharacterSequences){_,range,_,_ in
                let span = NSRange(range,in:part.string)
                guard let f = part.attribute(.font,at:span.location,effectiveRange:nil) as? NSFont else{return}
                result.append(DialGlyph(text:part.attributedSubstring(from:span),
                    x:r.minX+CTLineGetOffsetForStringIndex(line,span.location,nil),y:r.midY-mid,font:f))
            }
        }
        return result
    }
}
extension Receipt {
    func drawDial(_ pair:([DialGlyph],[DialGlyph]),row:R,done:Bool,color:C){
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        row.clip()
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.setBlendMode(dark ? .screen:.multiply)
        let (a,b) = pair
        var changed = 0
        for i in 0..<max(a.count,b.count) {
            let old = i<a.count ? a[i]:b[i], new = i<b.count ? b[i]:a[i]
            let x = old.x+(new.x-old.x)*rollProgress
            let y = row.midY+old.y+(new.y-old.y)*rollProgress
            let same = i<a.count && i<b.count && old.font == new.font && old.text.string == new.text.string
            let delay = CGFloat(changed%4)*0.035
            let p = max(0,min(1,(rollProgress-delay)/0.895))
            let sign = rollDirection*(changed%3 == 1 ? -1:1)
            NSGraphicsContext.saveGraphicsState()
            R(x:row.minX+58,y:y-11.5,width:row.width-80,height:23).clip()
            func printGlyph(_ g:DialGlyph,_ dy:CGFloat) {
                ctx.setAlpha(0.93)
                g.text.draw(at:NSPoint(x:x,y:y+dy-g.text.size().height/2))
            }
            if same {printGlyph(new,0)}
            else {
                if i<a.count {printGlyph(old,-23*sign*p)}
                if i<b.count {printGlyph(new,23*sign*(1-p))}
                changed += 1
            }
            NSGraphicsContext.restoreGraphicsState()
            if done {line([NSPoint(x:x,y:y),NSPoint(x:x+old.text.size().width*(1-rollProgress)+new.text.size().width*rollProgress,y:y)],color,1.2)}
        }
    }
}
