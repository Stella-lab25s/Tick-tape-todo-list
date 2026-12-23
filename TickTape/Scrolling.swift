import AppKit

extension Receipt {
    var maxScroll:CGFloat { max(0,total-viewport.height) }
    func stopScroll(){
        glide?.invalidate();glide = nil;pull = 0;rebound = nil
        offset = min(maxScroll,max(0,offset))
        needsDisplay = true;updateTips()
    }
    func scrollList(_ event:NSEvent){
        guard !folded,!scaling,!moving,!transitioning,drag == nil else{return}
        endRowMotion();finishMarks()
        let delta = -event.scrollingDeltaY / zoom * (event.hasPreciseScrollingDeltas ? 1:22)
        if !event.momentumPhase.isEmpty {
            if momentumBlocked || rebound != nil || (delta<0 && (offset<0 || goal<0)) || (delta>0 && (offset>maxScroll || goal>maxScroll)) {return}
        }
        if event.momentumPhase.isEmpty && (event.phase == .began || delta != 0) {momentumBlocked = false}
        if delta != 0 {pushScroll(delta)}
        if event.phase == .ended || event.phase == .cancelled {releaseAt = min(releaseAt,CACurrentMediaTime()+0.035)}
    }
    func pushScroll(_ delta:CGFloat){
        let limit = maxScroll
        guard !shown.isEmpty else{return}
        hover = nil
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            offset = min(limit,max(0,offset+delta));updateTips();needsDisplay = true;return
        }
        let now = CACurrentMediaTime()
        if rebound != nil {rebound = nil;goal = min(limit,max(0,offset))}
        if glide == nil {removeAllToolTips();goal = offset;lastFrame = now}
        // Reversing a gesture immediately cancels lag and edge resistance.
        if (goal-offset)*delta < 0 || goal<0 && delta>0 || goal>limit && delta<0 {
            goal = min(limit,max(0,offset));pull = 0
        }
        let raw = min(limit,max(0,goal))+pull+delta
        let edge = min(limit,max(0,raw))
        let over = raw-edge
        let span = min(150,max(36,viewport.height*0.52))
        pull = min(span*8,max(-span*8,over))
        goal = edge+span*pull/(span*1.45+abs(pull))
        releaseAt = now+0.085
        if glide == nil {
            let t = Timer(timeInterval:1/60.0,repeats:true){[weak self] t in
                guard let v = self else {t.invalidate();return}
                v.advanceScroll(CACurrentMediaTime())
            }
            glide = t;RunLoop.main.add(t,forMode:.common)
        }
    }
    func advanceScroll(_ now:Double){
        let dt = max(0,min(0.05,now-lastFrame));lastFrame = now
        let released = now>=releaseAt
        if released && rebound == nil && (goal<0 || goal>maxScroll) {
            let edge = min(maxScroll,max(0,goal))
            if (offset-edge)*(goal-edge)>0 {
                momentumBlocked = true
                rebound = (now,edge,offset-edge)
                goal = edge;pull = 0
            }
        }
        if let bounce = rebound {
            // One inward overshoot, then settle without crossing the edge again.
            let u = min(1,(now-bounce.start)/0.40)
            offset = bounce.edge+bounce.distance*(1-u)*(1-u)*(1+2*u-6.5*u*u)
            if u>=1 {offset = bounce.edge;rebound = nil}
        } else {
            offset += (goal-offset)*(1-exp(-dt*38))
        }
        setNeedsDisplay(viewport)
        let settled = released && rebound == nil && abs(goal-offset)<0.12
        if settled {offset = goal}
        let switching = followEditor(dt)
        if settled && !switching {stopScroll()}
    }
    func drawScrollIndicator(){
        guard glide != nil,maxScroll>0 else{return}
        let h = viewport.height
        let bar = max(15,h*h/total)
        let fraction = min(1,max(0,offset/maxScroll))
        let edge = offset<0 || offset>maxScroll
        (edge ? red:ink).withAlphaComponent(edge ? 0.60:0.28).setFill()
        P(roundedRect:R(x:viewport.maxX-10,y:top+fraction*(h-bar),width:2.5,height:bar),xRadius:1.25,yRadius:1.25).fill()
    }
    func controlTextDidChange(_ note:Notification){
        scheduleDraft()
        if note.object as? NSTextField === name {
            if let editor = name.currentEditor() as? NSTextView,!editor.hasMarkedText(){matchDraft(editor.string)}
            return
        }
        guard note.object as? NSTextField === time,let editor = time.currentEditor() as? NSTextView,
              !editor.hasMarkedText() else{return}
        time.textColor = ink
        let raw = editor.string
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,let host = layer {
            let pulse = CALayer()
            pulse.frame = R(x:time.frame.minX-2,y:time.frame.minY-2,width:time.frame.width+4,height:23)
            pulse.cornerRadius = 4;pulse.backgroundColor = red.cgColor;pulse.opacity = 0
            host.sublayers?.first(where:{$0.name == "typingTime"})?.removeFromSuperlayer()
            pulse.name = "typingTime"
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            CATransaction.setCompletionBlock { [weak pulse] in pulse?.removeFromSuperlayer() }
            host.insertSublayer(pulse,at:0)
            let a = CAKeyframeAnimation(keyPath:"opacity")
            a.values = [0,0.12,0];a.duration = 0.27
            pulse.add(a,forKey:"typing")
            CATransaction.commit()
        }
        if raw.count == 4,!raw.contains(":"),!raw.contains("："),let formatted = clockText(raw) {
            editor.string = formatted
            editor.setSelectedRange(NSRange(location:5,length:0))
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let a = CABasicAnimation(keyPath:"opacity")
                a.fromValue = 0.45;a.toValue = 1;a.duration = 0.20
                time.layer?.add(a,forKey:"format")
            }
        }
    }
    func showTime(_ id:UUID){
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else{return}
        clockID = id;clockStart = CACurrentMediaTime();animateInk()
    }
    func printTime(_ t:TaskRow,_ x:CGFloat,_ y:CGFloat,_ color:C){
        guard clockID == t.id,let start = clockStart else {label(t.time,x,y,mono(15),color);return}
        let u = min(1,max(0,(CACurrentMediaTime()-start)/0.33))
        let progress = 1-pow(1-u,3)
        label(t.time,x,y+5*(1-progress),mono(15),color.withAlphaComponent(color.alphaComponent*progress))
    }
}
