import AppKit

enum FooterAction {case undo,redo}

extension Receipt {
    var clockFont:NSFont { NSFont(name:"AmericanTypewriter",size:13) ?? mono(13) }
    var actionRect:R { R(x:sheet.minX+10,y:name.frame.minY+10-17,width:46,height:34) }
    var undoRect:R {R(x:sheet.minX+52,y:sheet.maxY-111,width:196,height:34)}
    func setFooter(_ action:FooterAction?){
        undoTimer?.invalidate();undoTimer = nil
        if action != footerAction {
            footerFrom = footerAction;footerAction = action
            footerStart = nil
            if !folded && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                footerStart = CACurrentMediaTime()
                animateInk()
            }
            needsDisplay = true
        }
        if action != nil {
            undoTimer = Timer.scheduledTimer(withTimeInterval:6,repeats:false){[weak self] _ in
                self?.setFooter(nil)
            }
        }
    }
    func removeRow(_ i:Int){
        var a = shown
        a.remove(at:i)
        animateChange(a,at:i,adding:false)
        setFooter(.undo)
    }
    func matchDraft(_ raw:String){
        func key(_ s:String)->String {
            String(s.lowercased().filter{$0.isLetter || $0.isNumber})
        }
        let q = key(raw)
        duplicate = nil
        defer {needsDisplay = true}
        guard !q.isEmpty else{return}
        func pairs(_ s:String)->Set<String> {Set(zip(s,s.dropFirst()).map{String($0.0)+String($0.1)})}
        let tokens = pairs(q)
        var best = 0.54
        for (i,row) in shown.enumerated() where i != editing {
            let k = key(row.text)
            if q == k {duplicate = i;break}
            guard min(q.count,k.count)>=3 else{continue}
            let other = pairs(k)
            let score = k.contains(q) || q.contains(k) ? 0.9 :
                Double(2*tokens.intersection(other).count)/Double(tokens.count+other.count)
            if score>best {best = score;duplicate = i}
        }
    }
    func updateTips(){
        if glide == nil {followEditor()}
        removeAllToolTips()
        guard !folded,glide == nil,motion == nil else{return}
        var y = top-offset
        for h in heights {
            if y>=viewport.maxY {break}
            let area = R(x:sheet.minX+57,y:y,width:210,height:h).intersection(viewport)
            if !area.isEmpty {addToolTip(area,owner:self,userData:nil)}
            y += h
        }
    }
    @objc func view(_ view:NSView,stringForToolTip tag:NSView.ToolTipTag,point:NSPoint,userData:UnsafeMutableRawPointer?)->String {
        guard glide == nil,let i = index(point) else{return ""}
        let t = shown[i]
        return t.text + (t.time.isEmpty ? "":"  ·  "+t.time)
    }
}

extension Receipt {
    // Keep the same field editor and selection throughout the handoff.
    @discardableResult func followEditor(_ dt:Double? = nil)->Bool {
        guard let i = editing,shown.indices.contains(i) else{return false}
        let row = rect(i)
        let outside = !viewport.intersects(row)
        // Ignore brief crossings during reversals and rubber-band recoil.
        if outside != editorDocked,let dt {
            boundaryTime += dt
            if boundaryTime >= 0.055 {
                editorDocked = outside
                editorSliding = true
                boundaryTime = 0
            }
        } else {
            boundaryTime = 0
            editorDocked = outside
        }
        let inline = min(viewport.maxY-16,max(top+16,row.midY))
        let target = editorDocked ? sheet.maxY-231:inline
        var y = target
        if editorSliding,let dt {
            // Exact critically damped spring. Retain velocity when the target reverses.
            let rate:CGFloat = 22
            let distance = actionRect.midY-target
            let slope = editorVelocity+rate*distance
            let decay = exp(-rate*dt)
            y += (distance+slope*dt)*decay
            editorVelocity = (editorVelocity-rate*slope*dt)*decay
            if abs(y-target)<0.15 && abs(editorVelocity)<4 {
                y = target;editorSliding = false;editorVelocity = 0
            }
        } else {
            editorSliding = false;editorVelocity = 0
        }
        let oldLift = lift
        if let dt {
            let desired:CGFloat = editorSliding ? min(1,max(abs(editorVelocity)/120,abs(y-target)/14)):0
            lift += (desired-lift)*(1-exp(-dt*(desired>lift ? 48:24)))
            if desired == 0 && lift<0.01 {lift = 0}
        } else {lift = 0}
        if oldLift != lift {setNeedsDisplay(R(x:sheet.minX,y:viewport.maxY,width:sheet.width,height:52))}
        if actionRect.midY != y {
            name.setFrameOrigin(NSPoint(x:name.frame.minX,y:y-10))
            time.setFrameOrigin(NSPoint(x:time.frame.minX,y:y-9))
            setNeedsDisplay(R(x:sheet.minX,y:viewport.maxY,width:sheet.width,height:52))
        }
        return editorSliding || boundaryTime>0 || lift>0
    }
}
