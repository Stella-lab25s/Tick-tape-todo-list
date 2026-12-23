import AppKit
import QuartzCore

extension Receipt {
    func slide(closing:Bool,hadStar:Bool = false) {
        guard side != 0, let layer, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            folded = closing;resize();if closing {remember()};return
        }
        delay?.invalidate()
        let vertical = (layer.superlayer?.isGeometryFlipped == true ? -1.0:1.0)*(bounds.height-50)
        let shift = atTop ? vertical:CGFloat(side)*(bounds.width-53)
        let anim = CABasicAnimation(keyPath:atTop ? "transform.translation.y":"transform.translation.x")
        anim.fromValue = closing ? 0:shift
        anim.toValue = closing ? shift:0
        // Match the side tab's travel speed even when the receipt grows taller.
        let sideDuration = closing ? 0.32:0.45
        let sideDistance = (bounds.width-53)*frame.width/bounds.width
        let travel = abs(vertical)*frame.height/bounds.height
        anim.duration = atTop ? sideDuration*travel/sideDistance:sideDuration
        anim.timingFunction = closing ? CAMediaTimingFunction(controlPoints:0.40,0,0.52,1):CAMediaTimingFunction(controlPoints:0.25,0.08,0.20,1)
        anim.fillMode = .forwards
        anim.isRemovedOnCompletion = false
        transitioning = true
        CATransaction.begin()
        let tab = atTop ? overlayTopTab(closing:closing,duration:anim.duration,hadStar:hadStar):nil
        CATransaction.setCompletionBlock { [weak self, weak tab] in
            defer {tab?.removeFromSuperview()}
            guard let v = self else{return}
            v.transitioning = false
            if closing && v.editing == nil && !v.moving && v.side != 0 {
                v.folded = true
                v.resize()
                v.remember()
            }
            v.layer?.removeAnimation(forKey:"slide")
            if tab != nil {
                v.layer?.removeAnimation(forKey:"topFade")
                v.displayIfNeeded()
            }
            v.checkExit()
        }
        layer.add(anim,forKey:"slide")
        CATransaction.commit()
    }
    func corner(_ left:Bool)->R {
        R(x:left ? sheet.minX-3:sheet.maxX-40,y:sheet.maxY-63,width:43,height:66)
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        if !folded {
            for left in [true,false] where side == 0 || atTop || left == (side>0) {
                if editing == nil {addCursorRect(corner(left),cursor:.resizeLeftRight)}
            }
        }
    }
    func scaleTo(_ q:NSPoint){
        let delta = (q.x-start.x)*(leftGrip ? -1:1)
        let dx = delta/initial.width, dy = (start.y-q.y)/initial.height
        let ratio = 1 + (abs(dx)>abs(dy) ? dx:dy)
        let limit = min(520,300*screen.height/530)
        paperWidth = min(limit,max(240,initial.width*ratio*300/348))
        resize()
    }
    func storeSize(){
        prefs.set(paperWidth,forKey:"width")
        prefs.set(customHeight,forKey:"height")
        remember()
    }
    func deleteRect(_ row:R)->R {
        R(x:row.maxX-35,y:row.midY-11,width:22,height:22)
    }
}

extension Receipt {
    // Keep all drawing, controls and hit testing in the same 300-point design space.
    var zoom:CGFloat {folded ? 1: min(paperWidth/300,screen.height/530,screen.width/348)}
    func mark(_ i:Int) {
        var rows = shown
        rows[i].done.toggle()
        saveRows(rows)
        let id = rows[i].id
        marks.removeValue(forKey:id)?.removeFromSuperlayer()
        guard rows[i].done,let layer,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        let r = rect(i), y = r.midY, x = sheet.minX
        let group = CALayer()
        group.frame = bounds
        group.isGeometryFlipped = false
        marks[id] = group
        layer.addSublayer(group)
        let runs = fragments(rows[i],r,ink)
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self,weak group] in
            guard let v = self,let g = group,v.marks[id] === g else{return}
            v.marks[id] = nil
            g.removeFromSuperlayer()
            v.needsDisplay = true
        }
        func stroke(_ pts:[NSPoint],_ color:C,_ thickness:CGFloat,_ delay:Double,_ duration:Double){
            let shape = CAShapeLayer(),path = CGMutablePath()
            path.addLines(between:pts)
            shape.frame = bounds;shape.path = path;shape.fillColor = nil
            shape.strokeColor = color.cgColor;shape.lineWidth = thickness;shape.lineCap = .round;shape.lineJoin = .round
            group.addSublayer(shape)
            let a = CABasicAnimation(keyPath:"strokeEnd")
            a.fromValue = 0;a.toValue = 1;a.duration = duration
            a.beginTime = CACurrentMediaTime()+delay;a.fillMode = .backwards
            a.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            shape.add(a,forKey:"ink")
        }
        stroke([.init(x:x+35,y:y),.init(x:x+40,y:y+5),.init(x:x+52,y:y-10)],red,2.7,0,0.19)
        for (n,pair) in runs.enumerated() {
            let run = pair.1
            stroke([.init(x:run.minX,y:run.midY),.init(x:run.maxX,y:run.midY)],ink.withAlphaComponent(0.62),1.2,0.105+Double(n)*0.16,runs.count == 1 ? 0.25:0.16)
        }
        CATransaction.commit()
        needsDisplay = true
    }
    func finishMarks(){
        guard !marks.isEmpty else{return}
        for g in marks.values {g.removeFromSuperlayer()}
        marks.removeAll();needsDisplay = true
    }
}

// The record is committed first. Only the temporary on-screen layout keeps a deleted row.
final class RowMotion {
    let index:Int,adding:Bool,height:CGFloat,fromOffset:CGFloat
    let start = CACurrentMediaTime()
    var restoring = false
    var initialHeight:CGFloat = 0,initialOpacity:CGFloat = 0
    var opacity:CGFloat, timer:Timer?
    init(_ index:Int,_ adding:Bool,_ height:CGFloat,_ offset:CGFloat){
        self.index = index;self.adding = adding;self.height = height;fromOffset = offset
        opacity = adding ? 0:1
    }
    deinit {timer?.invalidate()}
}
extension Receipt {
    func endRowMotion(){
        guard let m = motion else{return}
        m.timer?.invalidate();motion = nil
        if m.adding {heights[m.index] = m.height}
        else {shown.remove(at:m.index);heights.remove(at:m.index)}
        resize()
        if m.adding {offset = insertionOffset(m);updateTips()}
        needsDisplay = true;checkExit()
    }
    private func insertionOffset(_ m:RowMotion)->CGFloat {
        guard m.restoring else{return maxScroll}
        let start = heights.prefix(m.index).reduce(0,+)
        return min(maxScroll,max(0,min(start,max(m.fromOffset,start+m.height-viewport.height))))
    }
    func animateChange(_ rows:[TaskRow],at i:Int,adding:Bool,undo:Bool = false) {
        if !undo {setFooter(nil)}
        let reversing = undo && adding && motion?.adding == false && motion?.index == i
        let priorHeight = reversing ? heights[i]:0
        let priorOpacity = reversing ? motion?.opacity ?? 0:0
        if reversing {
            motion?.timer?.invalidate();motion = nil
            heights.remove(at:i)
        } else {endRowMotion()}
        guard !folded,!transitioning,!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {db.change(rows,undo:undo);refresh();checkExit();return}
        delay?.invalidate();finishMarks()
        db.change(rows,undo:undo)
        if adding {
            shown = db.record.active
            heights.insert(rowHeight(rows[i]),at:i)
        }
        let m = RowMotion(i,adding,heights[i],offset)
        m.restoring = undo && adding
        m.initialHeight = priorHeight;m.initialOpacity = priorOpacity
        motion = m
        stepRow(m)
        let t = Timer(timeInterval:1/60.0,repeats:true){[weak self,weak m] timer in
            guard let v = self,let motion = m,v.motion === motion else {timer.invalidate();return}
            v.stepRow(motion)
        }
        m.timer = t;RunLoop.main.add(t,forMode:.common)
    }
    private func stepRow(_ m:RowMotion){
        let u = (CACurrentMediaTime()-m.start)/(m.adding ? 0.32:0.34)
        if u >= 1 {endRowMotion();return}
        func curve(_ t:Double)->CGFloat {
            let x = max(0,min(1,t));return x*x*(3-2*x)
        }
        m.opacity = m.adding ? m.initialOpacity+(1-m.initialOpacity)*curve((u-0.15)/0.85):1-curve(u/0.58)
        let fraction = m.adding ? curve(u):1-curve((u-0.27)/0.73)
        heights[m.index] = m.initialHeight+(m.height-m.initialHeight)*fraction
        resize()
        if m.adding {
            let target = insertionOffset(m)
            offset = min(maxScroll,m.fromOffset+(target-m.fromOffset)*curve(u))
        }
    }
}

// One short timer drives both ink expansion and the changing halves of a flip digit.
extension Receipt {
    var inputDuration:Double {editing == shown.count ? 0.40:0.26}
    func animateInk(){
        guard inkTimer == nil else{return}
        let timer = Timer(timeInterval:1/60.0,repeats:true){[weak self] t in
            guard let v = self else{t.invalidate();return}
            let now = CACurrentMediaTime()
            if let start = v.inputStart, now-start >= v.inputDuration {v.inputStart = nil}
            if let start = v.flipStart, now-start >= 0.36 {v.flipStart = nil}
            v.needsDisplay = true
            if let start = v.clockStart,now-start >= 0.33 {v.clockStart = nil;v.clockID = nil}
            if let start = v.footerStart,now-start >= 0.28 {v.footerStart = nil;v.footerFrom = nil}
            if v.footerStart == nil && v.inputStart == nil && v.flipStart == nil && v.clockStart == nil {t.invalidate();v.inkTimer = nil}
        }
        inkTimer = timer;RunLoop.main.add(timer,forMode:.common)
    }
    func revealInput(){
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        inputStart = CACurrentMediaTime();animateInk()
        for f in [name,time] {
            let a = CABasicAnimation(keyPath:"opacity")
            a.duration = 0.23;a.fromValue = 0;a.toValue = 1
            if editing == shown.count {
                if f === name {
                    a.fromValue = 0.85
                } else {
                    a.beginTime = CACurrentMediaTime()+0.09
                    a.fillMode = .backwards
                    a.duration = 0.28
                    let drift = CABasicAnimation(keyPath:atTop ? "transform.translation.y":"transform.translation.x")
                    drift.fromValue = -6;drift.toValue = 0;drift.duration = 0.36
                    drift.timingFunction = CAMediaTimingFunction(name:.easeOut)
                    f.layer?.add(drift,forKey:"lift")
                }
            } else {
                a.fromValue = 0.55
                let lift = CABasicAnimation(keyPath:"transform.translation.y")
                lift.fromValue = -3;lift.toValue = 0;lift.duration = 0.25
                lift.timingFunction = CAMediaTimingFunction(name:.easeOut)
                f.layer?.add(lift,forKey:"lift")
            }
            f.layer?.add(a,forKey:"appear")
        }
    }
    func updateStats(_ values:[String]) -> Double? {
        if values != counter {
            previous = counter;counter = values
            if previous.count == values.count && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                flipStart = CACurrentMediaTime();animateInk()
            } else {flipStart = nil}
        }
        guard let start = flipStart else{return nil}
        return min(1,max(0,(CACurrentMediaTime()-start)/0.36))
    }
    func drawCount(_ index:Int,_ y:CGFloat,_ phase:Double?){
        let value = counter[index]
        let size:CGFloat = index == 0 ? 17:13
        let font = mono(size)
        let color = ink.withAlphaComponent(index == 0 ? 1:0.82)
        let step = ("0" as NSString).size(withAttributes:[.font:font]).width
        let right = sheet.maxX-29
        guard let u = phase else{label(value,right-step*CGFloat(value.count),y,font,color);return}
        let width = max(previous[index].count,value.count)
        func pad(_ s:String)->[Character]{Array(String(repeating:" ",count:width-s.count)+s)}
        let old = pad(previous[index])
        let startX = right-step*CGFloat(width)
        for (i,digit) in pad(value).enumerated(){
            let left = startX + CGFloat(i)*step
            if old[i] == digit {label(String(digit),left,y,font,color);continue}
            func half(_ ch:Character,_ upper:Bool,_ scale:Double){
                guard scale>0.01 else{return}
                NSGraphicsContext.saveGraphicsState()
                R(x:left-0.5,y:upper ? y-12:y,width:step+1,height:12).clip()
                let ctx = NSGraphicsContext.current!.cgContext
                ctx.translateBy(x:left,y:y);ctx.scaleBy(x:1,y:scale)
                label(String(ch),0,0,font,color.withAlphaComponent(color.alphaComponent*(0.5+0.5*scale)))
                NSGraphicsContext.restoreGraphicsState()
            }
            half(digit,true,1);half(old[i],false,1)
            let upper = u<0.5,scale = abs(cos(u * Double.pi))
            NSGraphicsContext.saveGraphicsState()
            let strip = R(x:left,y:upper ? y-size*0.65*scale:y,width:step,height:size*0.65*scale)
            (dark ? C(white:0.19,alpha:1):C(red:0.94,green:0.90,blue:0.84,alpha:1)).setFill()
            strip.fill()
            half(upper ? old[i]:digit,upper,scale)
            ink.withAlphaComponent(0.22).setFill();R(x:left,y:y,width:step,height:0.5).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
