import AppKit

final class Notice:NSView {
    weak var owner:Receipt?
    var task = TaskRow(text:"")
    var imported = [TaskRow]()
    var count:Int {imported.count}
    var expanded = false
    var frames = [R]()
    var scroll:CGFloat = 0
    var hover:Int?
    var listRect:R {R(x:12,y:79,width:246,height:max(0,bounds.height-96))}
    var overflow:CGFloat {max(0,(frames.last?.maxY ?? 0)-listRect.height)}
    func expandBatch(){
        guard count>1,!expanded,let v = owner,let panel = window else{return}
        expanded = true;v.holdNotice();v.unread = false;v.needsDisplay = true
        var top:CGFloat = 0
        for row in imported {
            let a = v.title(row.text,v.ink)
            let h = ceil(a.boundingRect(with:NSSize(width:row.time.isEmpty ? 206:153,height:10000),options:.usesLineFragmentOrigin).height)
            let height = max(40,h+19)
            frames.append(R(x:13,y:top,width:242,height:height))
            top += height
        }
        let s = v.screen
        let height = min(floor(s.height*0.65/8)*8,ceil((top+96)/8)*8)
        var f = panel.frame
        if f.midY > s.midY {f.origin.y = f.maxY-height}
        f.origin.y = min(max(s.minY,f.minY),s.maxY-height)
        f.size.height = height
        panel.setFrame(f,display:true);panel.invalidateShadow()
        needsDisplay = true
    }
    func row(at p:NSPoint)->Int? {
        guard listRect.contains(p) else{return nil}
        return frames.firstIndex{$0.contains(.init(x:p.x,y:p.y-listRect.minY+scroll))}
    }
    override func scrollWheel(with e:NSEvent){
        guard expanded else{return}
        scroll = min(overflow,max(0,scroll-e.scrollingDeltaY*(e.hasPreciseScrollingDeltas ? 1:24)))
        hover = nil;needsDisplay = true
    }
    override func mouseMoved(with e:NSEvent){
        guard expanded else{return}
        let i = row(at:convert(e.locationInWindow,from:nil))
        if hover != i {hover = i;needsDisplay = true}
    }
    func drawList(_ v:Receipt){
        if !v.queued.isEmpty {v.label("待看 \(v.queued.count) 批",143,60,chinese(12),v.red)}
        v.label("关闭",219,60,chinese(13),v.red)
        NSGraphicsContext.saveGraphicsState()
        listRect.clip()
        for (i,t) in imported.enumerated(){
            let r = frames[i].offsetBy(dx:0,dy:listRect.minY-scroll)
            if !r.intersects(listRect){continue}
            if hover == i {v.red.withAlphaComponent(0.09).setFill();P(roundedRect:r,xRadius:4,yRadius:4).fill()}
            v.label(String(format:"%02d",i+1),18,r.minY+19,mono(11),v.red)
            let a = v.title(t.text,v.ink)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(v.dark ? .screen:.multiply)
            a.draw(with:R(x:41,y:r.minY+9,width:t.time.isEmpty ? 206:153,height:r.height-12),options:.usesLineFragmentOrigin)
            NSGraphicsContext.restoreGraphicsState()
            v.label(t.time,207,r.minY+19,mono(13))
            if i+1<count {v.ink.withAlphaComponent(0.15).setFill();R(x:18,y:r.maxY-1,width:230,height:0.7).fill()}
        }
        if overflow>0 {
            let h = max(18,listRect.height*listRect.height/(listRect.height+overflow))
            v.ink.withAlphaComponent(0.35).setFill()
            P(roundedRect:R(x:254,y:listRect.minY+(listRect.height-h)*scroll/overflow,width:3,height:h),xRadius:1.5,yRadius:1.5).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
    var clock = ""
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach{removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited],owner:self))
    }
    override func mouseEntered(with event:NSEvent){owner?.holdNotice()}
    override func mouseExited(with event:NSEvent){hover = nil;needsDisplay = true;if !expanded {owner?.resumeNotice()}}
    override var isFlipped:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func mouseDown(with event:NSEvent){
        guard let v = owner else{return}
        if count>1 {
            if !expanded {expandBatch();return}
            let p = convert(event.locationInWindow,from:nil)
            if p.y<79 {v.dismissNotice();v.checkExit();return}
            guard let i = row(at:p) else{return}
            task = imported[i]
        }
        v.unread = false;v.dismissNotice();v.stopScroll()
        v.unfold();v.window?.orderFrontRegardless()
        if let i = v.shown.firstIndex(where:{$0.id == task.id}) {
            v.offset = max(0,min(v.offset+v.rect(i).midY-v.viewport.midY,v.total-v.viewport.height));v.updateTips()
        }
        v.needsDisplay = true
    }
    override func draw(_ dirtyRect:R){
        guard let v = owner else{return}
        let edge = P()
        edge.move(to:.init(x:4,y:0))
        let steps = Int(bounds.height/4)
        for i in 0...steps {edge.line(to:.init(x:i%2==0 ? 266:270,y:CGFloat(i)*4))}
        for i in (0...steps).reversed(){edge.line(to:.init(x:i%2==0 ? 4:0,y:CGFloat(i)*4))}
        edge.close();edge.addClip()
        texture.draw(in:bounds,from:R(x:v.dark ? 855:149,y:434,width:530,height:190),operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        C.white.withAlphaComponent(0.35).setStroke();edge.stroke()
        v.label("✦",17,22,.systemFont(ofSize:16),v.red)
        v.label("ChatGPT · Dot",39,23,NSFont(name:"SpecialElite-Regular",size:15) ?? mono(14))
        v.label(clock,211,22,mono(13),v.ink.withAlphaComponent(0.82))
        for x in stride(from:19,through:246,by:9){v.ink.withAlphaComponent(0.65).setFill();R(x:x,y:41,width:5,height:1).fill()}
        v.label("已添加 \(count) 项待办",19,60,chinese(14),v.ink.withAlphaComponent(0.8))
        if expanded {drawList(v);return}
        if count>1 {v.label("查看全部 ›",182,60,chinese(13),v.red)}
        let p = NSMutableParagraphStyle();p.lineBreakMode = .byTruncatingTail
        let text = NSMutableAttributedString(attributedString:v.title(task.text,v.ink))
        text.addAttribute(.paragraphStyle,value:p,range:NSRange(location:0,length:text.length))
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.setBlendMode(v.dark ? .screen:.multiply);ctx.setAlpha(0.91)
        text.draw(with:R(x:19,y:85-text.size().height/2,width:task.time.isEmpty ? 232:176,height:22),options:[.usesLineFragmentOrigin,.truncatesLastVisibleLine])
        NSGraphicsContext.restoreGraphicsState()
        v.label(task.time,206,85,mono(15))

    }
}
let screenPositions = [
    ("nw","屏幕左上方"),("n","屏幕正上方"),("ne","屏幕右上方"),
    ("w","屏幕左侧"),("e","屏幕右侧"),
    ("sw","屏幕左下方"),("s","屏幕正下方"),("se","屏幕右下方")
]
var placement:String {prefs.string(forKey:"noticeAnchor") ?? "se"}
extension Receipt {
    var noticeSeconds:Double {prefs.object(forKey:"noticeSeconds") == nil ? 12:prefs.double(forKey:"noticeSeconds")}
    func holdNotice(){
        guard let panel = notice else{return}
        delay?.invalidate()
        noticeTimer?.invalidate();noticeTimer = nil
        noticeGeneration += 1
        panel.alphaValue = 1
    }
    func resumeNotice(){
        guard let panel = notice,(panel.contentView as? Notice)?.expanded != true else{return}
        noticeTimer?.invalidate();noticeGeneration += 1
        let generation = noticeGeneration
        guard noticeSeconds > 0 else{return}
        noticeTimer = Timer.scheduledTimer(withTimeInterval:noticeSeconds,repeats:false){[weak self,weak panel] _ in
            guard let v = self,let panel,v.notice === panel,generation == v.noticeGeneration else{return}
            if panel.frame.contains(NSEvent.mouseLocation) {v.holdNotice();return}
            NSAnimationContext.runAnimationGroup({ a in
                a.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0:0.22
                panel.animator().alphaValue = 0
            },completionHandler:{[weak v,weak panel] in
                guard let panel,let v,v.notice === panel else{return}
                if v.noticeGeneration == generation {v.dismissNotice()} else {panel.alphaValue = 1}
            })
        }
        checkExit()
    }
    func noticeRect(near f:R,within s:R,preference:String)->R {
        if screenPositions.contains(where:{$0.0 == preference}) {
            let x = preference.contains("w") ? s.minX+32 : preference.contains("e") ? s.maxX-302:s.midX-135
            let y = preference.contains("n") ? s.maxY-140 : preference.contains("s") ? s.minY+60:s.midY-56
            return R(x:round(x),y:round(y),width:270,height:112)
        }
        let above = R(x:f.midX-135,y:f.maxY+5,width:270,height:112)
        let below = R(x:f.midX-135,y:f.minY-117,width:270,height:112)
        let left = R(x:f.minX-275,y:f.midY-56,width:270,height:112)
        let right = R(x:f.maxX+5,y:f.midY-56,width:270,height:112)
        let automatic = folded && !atTop ? [right,left,above,below]:[above,below,right,left]
        let preferred = ["left":left,"right":right,"top":above,"bottom":below][preference]
        let candidates = (preferred.map{[$0]} ?? []) + automatic
        for var rect in candidates {
            if rect == above || rect == below {rect.origin.x = min(max(rect.minX,s.minX),s.maxX-270)}
            else {rect.origin.y = min(max(rect.minY,s.minY),s.maxY-112)}
            if s.contains(rect) {return rect}
        }
        return R(x:s.maxX-278,y:s.maxY-120,width:270,height:112)
    }
    func repositionNotice(){
        guard let panel = notice,let w = window,(panel.contentView as? Notice)?.expanded != true else{return}
        panel.setFrame(noticeRect(near:w.frame,within:screen,preference:placement),display:true)
    }
    func dismissNotice(){
        noticeTimer?.invalidate();noticeTimer = nil
        notice?.orderOut(nil);notice = nil
        highlights.removeAll();needsDisplay = true
        if !queued.isEmpty {notifyAdded(queued.removeFirst())}
    }
    func notifyAdded(_ rows:[TaskRow]){
        guard let w = window,let first = rows.first else{return}
        if notice != nil && ((notice?.contentView as? Notice)?.expanded == true || !queued.isEmpty) {
            queued.append(rows);notice?.contentView?.needsDisplay = true;return
        }
        dismissNotice()
        unread = folded;highlights = Set(rows.map{$0.id});needsDisplay = true
        let frame = noticeRect(near:w.frame,within:screen,preference:placement)
        let horizontal = frame.minX >= w.frame.maxX || frame.maxX <= w.frame.minX
        let dx:CGFloat = horizontal ? (frame.midX>w.frame.midX ? -24:24):0
        let dy:CGFloat = horizontal ? 0:(frame.midY>w.frame.midY ? -18:18)
        let panel = NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false;panel.backgroundColor = .clear;panel.hasShadow = true
        panel.hidesOnDeactivate = false;panel.level = .floating;panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        let view = Notice(frame:R(origin:.zero,size:frame.size))
        let fmt = DateFormatter();fmt.dateFormat = "HH:mm"
        view.owner = self;view.clock = fmt.string(from:Date());view.task = first;view.imported = rows;panel.acceptsMouseMovedEvents = true
        view.wantsLayer = true;panel.contentView = view;notice = panel
        panel.orderFrontRegardless()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = 0
            panel.setFrameOrigin(NSPoint(x:frame.minX+dx,y:frame.minY+dy))
            NSAnimationContext.runAnimationGroup { a in
                a.duration = 0.32;a.timingFunction = CAMediaTimingFunction(name:.easeOut)
                panel.animator().alphaValue = 1;panel.animator().setFrame(frame,display:true)
            }
        }
        if frame.contains(NSEvent.mouseLocation) {holdNotice()} else {resumeNotice()}
    }
}
