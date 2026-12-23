import AppKit

final class Notice:NSView {
    weak var owner:Receipt?
    var task = TaskRow(text:"")
    var imported = [TaskRow]()
    var count:Int {imported.count}
    var expanded = false
    var preview = false, returnedToSummary = false, dragging = false
    var press = NSPoint.zero, panelOrigin = NSPoint.zero
    var frames = [R]()
    var scroll:CGFloat = 0
    var hover:Int?
    var listRect:R {R(x:12,y:79,width:246,height:max(0,bounds.height-96))}
    var overflow:CGFloat {max(0,(frames.last?.maxY ?? 0)-listRect.height)}
    func expandBatch(){
        guard count>1,!expanded,let v = owner,let panel = window else{return}
        frames.removeAll();scroll = 0;hover = nil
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
        panel.setFrame(f,display:true);panel.invalidateShadow();panel.invalidateCursorRects(for:self)
        needsDisplay = true
    }
    func collapseBatch(){
        guard expanded,let v = owner,let panel = window,let w = v.window else{return}
        returnedToSummary = preview;expanded = false;hover = nil;scroll = 0;frames.removeAll()
        let f = v.noticeRect(near:w.frame,within:v.screen,preference:placement)
        panel.setFrame(f,display:true,animate:!NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        panel.invalidateShadow();panel.invalidateCursorRects(for:self);needsDisplay = true
        if f.contains(NSEvent.mouseLocation) {v.holdNotice()} else {v.resumeNotice()}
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
        v.label("收起",219,60,chinese(13),v.red)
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
    override func mouseExited(with event:NSEvent){guard !dragging,window?.ignoresMouseEvents != true else{return};hover = nil;needsDisplay = true;if !expanded {owner?.resumeNotice()}}
    override var isFlipped:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func resetCursorRects(){
        super.resetCursorRects()
        if preview && !expanded {addCursorRect(bounds,cursor:.openHand)}
    }
    override func mouseDown(with event:NSEvent){
        guard let panel = window else{return}
        press = NSEvent.mouseLocation;panelOrigin = panel.frame.origin
        dragging = false
        owner?.holdNotice()
    }
    override func mouseDragged(with event:NSEvent){
        guard preview,!expanded,let panel = window,let v = owner else{return}
        let q = NSEvent.mouseLocation
        let dx = q.x-press.x,dy = q.y-press.y
        guard dragging || hypot(dx,dy)>4 else{return}
        if !dragging {dragging = true;NSCursor.closedHand.set()}
        let s = v.screen
        let point = NSPoint(x:min(s.maxX-panel.frame.width,max(s.minX,panelOrigin.x+dx)),
                            y:min(s.maxY-panel.frame.height,max(s.minY,panelOrigin.y+dy)))
        panel.setFrameOrigin(point)
    }
    override func mouseUp(with event:NSEvent){
        guard let v = owner,let panel = window else{return}
        if dragging {
            dragging = false;NSCursor.arrow.set()
            let key = v.closestAnchor(panel.frame,within:v.screen)
            prefs.set(key,forKey:"noticeAnchor")
            let target = v.noticeRect(near:.zero,within:v.screen,preference:key)
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {panel.setFrame(target,display:true)}
            else {NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name:.easeOut)
                panel.animator().setFrame(target,display:true)
            }}
            if !target.contains(NSEvent.mouseLocation) {v.resumeNotice()}
            return
        }
        guard bounds.contains(convert(event.locationInWindow,from:nil)) else {
            if !expanded {v.resumeNotice()}
            return
        }
        if preview && expanded {collapseBatch();return}
        if preview && returnedToSummary {v.fadeNotice();return}
        if count>1 {
            let p = convert(event.locationInWindow,from:nil)
            if !expanded {
                if p.x >= 229 && p.y >= 43 && p.y<78 {v.fadeNotice();return}
                expandBatch();return
            }
            if p.y<79 {collapseBatch();return}
            guard let i = row(at:p) else{return}
            task = imported[i]
        }
        v.unread = false;v.fadeNotice();v.stopScroll()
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
        if count>1 {v.label(returnedToSummary ? "点击关闭":"查看全部",165,60,chinese(13),v.red);v.label("×",240,60,mono(17),v.ink)}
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
            v.fadeNotice()
        }
        checkExit()
    }
    func noticeOffset(_ f:R,near w:R,preference key:String)->NSPoint {
        switch key {
        case "sw","s","se":return NSPoint(x:0,y:-20)
        case "nw","n","ne":return NSPoint(x:0,y:20)
        case "w":return NSPoint(x:-24,y:0)
        case "e":return NSPoint(x:24,y:0)
        default:
            if f.minY >= w.maxY {return NSPoint(x:0,y:20)}
            if f.maxY <= w.minY {return NSPoint(x:0,y:-20)}
            return NSPoint(x:f.midX<w.midX ? -24:24,y:0)
        }
    }
    func fadeNotice(){
        guard let panel = notice,let w = window else{return}
        noticeTimer?.invalidate();noticeTimer = nil
        noticeGeneration += 1
        panel.ignoresMouseEvents = true
        let token = noticeGeneration
        let f = panel.frame
        let d = noticeOffset(f,near:w.frame,preference:placement)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {dismissNotice();return}
        NSAnimationContext.runAnimationGroup({ a in
            a.duration = 0.22;a.timingFunction = CAMediaTimingFunction(name:.easeIn)
            panel.animator().alphaValue = 0
            panel.animator().setFrame(f.offsetBy(dx:d.x,dy:d.y),display:true)
        },completionHandler:{[weak self,weak panel] in
            guard let v = self,let panel,v.notice === panel else{return}
            if token == v.noticeGeneration {v.dismissNotice()}
            else {panel.ignoresMouseEvents = false;panel.alphaValue = 1;v.repositionNotice()}
        })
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
    func closestAnchor(_ frame:R,within area:R)->String{
        func distance(_ key:String)->CGFloat{
            let f = noticeRect(near:.zero,within:area,preference:key)
            return hypot(f.midX-frame.midX,f.midY-frame.midY)
        }
        return screenPositions.min{distance($0.0)<distance($1.0)}?.0 ?? "se"
    }
    func repositionNotice(){
        guard let panel = notice,let w = window,(panel.contentView as? Notice)?.expanded != true else{return}
        guard !panel.ignoresMouseEvents,(panel.contentView as? Notice)?.dragging != true else{return}
        let target = noticeRect(near:w.frame,within:screen,preference:placement)
        if target != panel.frame {panel.setFrame(target,display:true)}
    }
    func dismissNotice(){
        noticeTimer?.invalidate();noticeTimer = nil
        notice?.orderOut(nil);notice = nil
        highlights.removeAll();needsDisplay = true
        if !queued.isEmpty {notifyAdded(queued.removeFirst())}
    }
    func notifyAdded(_ rows:[TaskRow],preview:Bool = false){
        guard let w = window,let first = rows.first else{return}
        if preview && notice != nil {return}
        if notice != nil && ((notice?.contentView as? Notice)?.expanded == true || !queued.isEmpty) {
            queued.append(rows);notice?.contentView?.needsDisplay = true;return
        }
        dismissNotice()
        unread = folded;highlights = Set(rows.map{$0.id});needsDisplay = true
        let frame = noticeRect(near:w.frame,within:screen,preference:placement)
        let d = noticeOffset(frame,near:w.frame,preference:placement)
        let panel = NSPanel(contentRect:frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false;panel.backgroundColor = .clear;panel.hasShadow = true
        panel.hidesOnDeactivate = false;panel.level = .floating;panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
        let view = Notice(frame:R(origin:.zero,size:frame.size))
        let fmt = DateFormatter();fmt.dateFormat = "HH:mm"
        view.preview = preview
        view.owner = self;view.clock = fmt.string(from:Date());view.task = first;view.imported = rows;panel.acceptsMouseMovedEvents = true
        view.wantsLayer = true;panel.contentView = view;notice = panel
        let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animate {
            panel.alphaValue = 0
            panel.setFrameOrigin(NSPoint(x:frame.minX+d.x,y:frame.minY+d.y))
        }
        panel.orderFrontRegardless()
        if animate {
            NSAnimationContext.runAnimationGroup { a in
                a.duration = 0.32;a.timingFunction = CAMediaTimingFunction(name:.easeOut)
                panel.animator().alphaValue = 1;panel.animator().setFrame(frame,display:true)
            }
        }
        if frame.contains(NSEvent.mouseLocation) {holdNotice()} else {resumeNotice()}
    }
}
