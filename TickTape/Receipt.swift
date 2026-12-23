import AppKit
final class Receipt:NSView,NSTextFieldDelegate {
    var queued = [[TaskRow]]()
    var duplicate:Int?,undoTimer:Timer?
    var footerAction:FooterAction?,footerFrom:FooterAction?,footerStart:Double?
    var draftTimer:Timer?,draftWarning = ""
    var drafts = [UUID?:(text:String,time:String)]()
    var lift:CGFloat = 0
    var pendingImportLayout = false
    var momentumBlocked = false
    var rebound:(start:Double,edge:CGFloat,distance:CGFloat)?
    var editorDocked = false, editorSliding = false
    var editorVelocity:CGFloat = 0, boundaryTime:Double = 0
    var pull:CGFloat = 0
    let db:Store
    var noticeGeneration = 0
    var notice:NSPanel?,noticeTimer:Timer?,unread = false
    var highlights = Set<UUID>()
    var inputStart:Double?,flipStart:Double?,inkTimer:Timer?
    var counter = [String](),previous = [String]()
    var motion:RowMotion?
    var marks = [UUID:CALayer]()
    var shown:[TaskRow] = []
    var folded = false,side = 0,busy = false
    var hover:Int?,drag:Int?,drop:Int?,editing:Int?
    var start = NSPoint.zero,origin = NSPoint.zero
    var moving = false, scaling = false, leftGrip = false, transitioning = false
    var initial = R.zero
    var paperWidth:CGFloat = prefs.object(forKey:"width") as? Double ?? 300
    var customHeight:CGFloat = prefs.double(forKey:"height")
    var glide:Timer?,goal:CGFloat = 0,lastFrame = 0.0,releaseAt = 0.0
    var clockID:UUID?,clockStart:Double?
    var offset:CGFloat = 0
    var heights = [CGFloat]()
    var delay:Timer?
    let name = NSTextField(),time = NSTextField()
    init(_ db:Store){self.db = db;super.init(frame:.zero)
        for field in [name,time] {
            field.wantsLayer = true;field.isHidden = true;field.delegate = self;field.isBezeled = false
            field.focusRingType = .none;field.usesSingleLineMode = true
            field.cell?.isScrollable = true;addSubview(field)
        }
        name.placeholderString = "输入待办"; time.placeholderString = "HH:mm"
        time.font = mono(15)
    }
    required init?(coder:NSCoder){fatalError()}
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func draw(_ dirtyRect:R){drawSheet()}
    override func viewDidChangeEffectiveAppearance(){super.viewDidChangeEffectiveAppearance();needsDisplay = true}
    var sheet:R {R(x:24,y:18,width:300,height:bounds.height-51)}
    var top:CGFloat {sheet.minY+156}
    var viewport:R {R(x:24,y:top,width:300,height:sheet.maxY-256-top)}
    var total:CGFloat {heights.reduce(0,+)}
    func textWidth(_ t:TaskRow)->CGFloat {300 - (t.time.isEmpty ? 100:159)}
    func rect(_ i:Int)->R {R(x:24,y:top+heights.prefix(i).reduce(0,+)-offset,width:300,height:i<heights.count ? heights[i]:0)}
    var screen:R { (window?.screen ?? NSScreen.main!).visibleFrame }
    func rowHeight(_ t:TaskRow)->CGFloat {
        let h = title(t.text,ink).boundingRect(with:NSSize(width:textWidth(t),height:100),options:.usesLineFragmentOrigin).height
        return h>24 ? 66:44
    }
    func refresh(){
        setFooter(nil)
        stopScroll();endRowMotion();finishMarks();shown = db.record.active
        drafts = drafts.filter { entry in entry.key == nil || shown.contains{$0.id == entry.key} }
        heights = shown.map(rowHeight)
        resize()
    }
    func resize(){
        guard let win = window else{return}
        let s = screen,old = win.frame
        let auto = min(max(530,s.height*0.78),463+max(8,total))
        let h = folded ? tabSize.height:min(s.height,round(zoom * (customHeight > 0 ? max(530,customHeight):auto)))
        let w:CGFloat = folded ? tabSize.width:round(348*zoom)
        var x = old.minX, y = old.maxY-h
        if atTop {
            x = round(old.midX-w/2);y = s.maxY-h
        } else if side != 0 {
            x = side<0 ? s.minX:s.maxX-w
            y = old.midY-h/2
        }
        if scaling {
            x = leftGrip ? initial.maxX-w:initial.minX
            y = initial.maxY-h
        }
        let frame = R(x:min(max(x,s.minX),s.maxX-w),y:min(max(y,s.minY),s.maxY-h),width:w,height:h)
        if win.frame != frame {win.setFrame(frame,display:false)}
        self.frame = R(origin:.zero,size:win.contentView!.bounds.size)
        bounds = R(x:0,y:0,width:folded ? tabSize.width:300+48,height:folded ? tabSize.height:h*348/w)
        win.invalidateCursorRects(for:self)
        if notice != nil {repositionNotice()}
        if !folded {offset = min(offset,max(0,total-viewport.height))}
        hover = nil;needsDisplay = true;updateTips()
    }
    func unfold(){
        delay?.invalidate()
        if folded {
            let hadStar = unread
            unread = false;folded = false;resize();displayIfNeeded()
            slide(closing:false,hadStar:hadStar)
        }
        if side != 0 {checkExit()}
    }
    func checkExit(){
        delay?.invalidate()
        guard side != 0,!folded,motion == nil,!busy,!moving,!scaling,!transitioning,editing == nil,drag == nil else{return}
        delay = Timer.scheduledTimer(withTimeInterval:0.8,repeats:false){[weak self] _ in
            guard let v = self,let win = v.window, !v.busy,v.editing == nil,!v.moving,!v.scaling,!v.transitioning,v.drag == nil,v.side != 0,v.notice?.frame.contains(NSEvent.mouseLocation) != true,!win.frame.contains(NSEvent.mouseLocation) else{return}
            v.slide(closing:true)
        }
    }
    override func updateTrackingAreas(){
        super.updateTrackingAreas()
        trackingAreas.forEach{removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:.zero,options:[.activeAlways,.inVisibleRect,.mouseEnteredAndExited,.mouseMoved],owner:self))
    }
    override func mouseEntered(with event:NSEvent){
        delay?.invalidate()
        if folded && !prefs.bool(forKey:"clickOnly") && NSEvent.pressedMouseButtons == 0 {
            delay = Timer.scheduledTimer(withTimeInterval:0.35,repeats:false){[weak self] _ in
                if let v = self,v.window?.frame.contains(NSEvent.mouseLocation) == true,NSEvent.pressedMouseButtons == 0 {v.unfold()}
            }
        }
    }
    override func mouseExited(with event:NSEvent){hover = nil;needsDisplay = true;checkExit()}
    func point(_ event:NSEvent)->NSPoint {convert(event.locationInWindow,from:nil)}
    func index(_ p:NSPoint)->Int? {viewport.contains(p) ? shown.indices.first{rect($0).contains(p)}:nil}
    override func mouseMoved(with event:NSEvent){
        let i = index(point(event));if hover != i {hover = i;needsDisplay = true}
    }
    override func scrollWheel(with event:NSEvent){scrollList(event)}
    func saveRows(_ a:[TaskRow]){db.change(a);refresh();checkExit()}
    @discardableResult func finish(_ save:Bool = true,switching:Bool = false)->Bool {
        guard let i = editing else{return true}
        stopScroll()
        let text = name.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
        var a = shown
        if save && !text.isEmpty {
            guard let value = clockText(time.stringValue) else {
                NSSound.beep();time.textColor = red;window?.makeFirstResponder(time);return false
            }
            if i == a.count {a.append(TaskRow(text:text))}
            a[i].text = text;a[i].time = value
        }
        drafts.removeValue(forKey:i == shown.count ? nil:shown[i].id)
        lift = 0
        for f in [name,time] {
            f.layer?.removeAnimation(forKey:"appear")
            f.layer?.removeAnimation(forKey:"lift")
        }
        let changedTime = i < a.count && !a[i].time.isEmpty && (i == shown.count || a[i].time != shown[i].time)
        layer?.sublayers?.first(where:{$0.name == "typingTime"})?.removeFromSuperlayer()
        duplicate = nil;inputStart = nil;editing = nil;name.isHidden = true;time.isHidden = true
        window?.makeFirstResponder(self)
        if pendingImportLayout && !switching {
            pendingImportLayout = false
            // A midnight rollover can archive completed rows during the edit.
            // Merge just the user's edit by ID, never replay the previous day's list.
            var live = db.record.active
            if live.map({$0.id}) != shown.map({$0.id}) {
                if a != shown {
                    if let k = live.firstIndex(where:{$0.id == a[i].id}) {live[k] = a[i]}
                    else {live.append(a[i])}
                    db.change(live)
                }
                refresh()
                if changedTime {showTime(a[i].id)}
                flushDrafts();return true
            }
            if a == shown {resize()}
        }
        if a.count>shown.count {animateChange(a,at:i,adding:true)} else if a != shown {saveRows(a)}
        if !switching {flushDrafts()}
        if changedTime {showTime(a[i].id)}
        needsDisplay = true;checkExit();return true
    }
    func edit(_ i:Int,_ isTime:Bool = false){
        stopScroll();endRowMotion()
        guard i <= shown.count else{return}
        if let old = editing {
            guard old != i else{return}
            let original = old < shown.count ? shown[old]:nil
            let draft = (name.stringValue,time.stringValue)
            finish(false,switching:true)
            if draft.0 != (original?.text ?? "") || draft.1 != (original?.time ?? "") {
                drafts[original?.id] = draft
            }
        }
        setFooter(nil);delay?.invalidate();editing = i
        name.placeholderString = i == shown.count ? "添加待办":"输入待办"
        let row = i == shown.count ? TaskRow(text:""):shown[i]
        let draft = drafts[i == shown.count ? nil:row.id]
        name.stringValue = draft?.text ?? row.text;time.stringValue = draft?.time ?? row.time;name.font = chinese(15)
        if draft != nil {matchDraft(name.stringValue)}
        if i<shown.count {
            if rect(i).maxY>viewport.maxY {offset += rect(i).maxY-viewport.maxY}
            if rect(i).minY<top {offset -= top-rect(i).minY}
        }
        editorDocked = false;editorSliding = false;editorVelocity = 0;boundaryTime = 0
        let mid = i == shown.count ? sheet.maxY-231:rect(i).midY
        time.placeholderAttributedString = NSAttributedString(string:"HH:mm",attributes:[.font:clockFont,.foregroundColor:ink.withAlphaComponent(0.55)])
        name.frame = R(x:sheet.minX+58,y:mid-10,width:142,height:21)
        time.frame = R(x:sheet.maxX-91,y:mid-9,width:66,height:19)
        for f in [name,time] {
            f.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
            f.drawsBackground = false
            f.alphaValue = 1;f.textColor = ink;f.isHidden = false
        }
        NSApp.activate(ignoringOtherApps:true);window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(isTime ? time:name)
        updateTips();revealInput();scheduleDraft()
        needsDisplay = true
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy cmd:Selector)->Bool {
        switch NSStringFromSelector(cmd) {
        case "insertNewline:":return finish()
        case "cancelOperation:":return finish(false)
        case "insertTab:","insertBacktab:":
            if control === time,let value = clockText(textView.string){time.stringValue = value}
            window?.makeFirstResponder(control === name ? time:name);return true
        default:return false
        }
    }
    override func mouseDown(with e:NSEvent){
        let saveHit = editing != nil && actionRect.contains(point(e))
        stopScroll()
        if transitioning || motion != nil {return}
        if folded {unfold();return}
        let p = point(e)
        if editing != nil {
            if p.y<top {
                start = NSEvent.mouseLocation;origin = window!.frame.origin;moving = true;return
            }
            if saveHit {finish()}
            else if undoRect.contains(p),let i = duplicate {
                offset = min(maxScroll,max(0,offset+rect(i).midY-viewport.midY));updateTips();needsDisplay = true
            } else if let i = index(p) {edit(i,p.x>sheet.maxX-97)}
            else if abs(p.y-(sheet.maxY-231))<19 && !editorDocked {edit(shown.count)}
            return
        }
        if undoRect.contains(p),let action = footerAction {
            if action == .redo {redoTask()} else {undoTask()}
            return
        }
        for left in [true,false] where side == 0 || atTop || left == (side>0) {
            if corner(left).contains(p) {
                finishMarks();delay?.invalidate();scaling = true;leftGrip = left
                initial = window!.frame;start = NSEvent.mouseLocation;return
            }
        }
        if p.y<sheet.minY+47 && p.x>sheet.maxX-59 {menuHere();return}
        if p.y<top {
            start = NSEvent.mouseLocation;origin = window!.frame.origin;moving = true;return
        }
        if abs(p.y-(sheet.maxY-231))<19 {edit(shown.count);return}
        if let i = index(p) {
            if p.x<sheet.minX+57 {mark(i)}
            else if deleteRect(rect(i)).contains(p) {removeRow(i)}
            else {drag = i;start = p}
        }
    }
    override func mouseDragged(with e:NSEvent){
        if scaling {scaleTo(NSEvent.mouseLocation);return}
        if moving {
            let q = NSEvent.mouseLocation
            window?.setFrameOrigin(NSPoint(x:origin.x+q.x-start.x,y:origin.y+q.y-start.y));repositionNotice()
        } else if drag != nil {
            let p = point(e)
            if abs(p.y-start.y)>4 || drop != nil {
                if p.y<top+10 {offset = max(0,offset-8)}
                if p.y>viewport.maxY-10 {offset = min(max(0,total-viewport.height),offset+8)}
                drop = shown.indices.first{rect($0).midY>p.y} ?? shown.count;needsDisplay = true
            }
        }
    }
    override func mouseUp(with e:NSEvent){
        if scaling {scaling = false;storeSize();checkExit();return}
        if moving {
            moving = false
            let f = window!.frame,s = screen
            side = snapEdge(f,in:s)
            prefs.set(side,forKey:"side")
            resize();remember();if side != 0 && editing == nil {slide(closing:true)};return
        }
        guard let i = drag else{return}
        drag = nil
        if let target = drop {
            drop = nil;var a = shown;let item = a.remove(at:i)
            a.insert(item,at:target>i ? target-1:target);saveRows(a)
        } else if i < shown.count {edit(i,start.x>sheet.maxX-97)}
    }
    func remember(){
        if let w = window {prefs.set(NSStringFromRect(w.frame),forKey:"frame")}
    }
    override func rightMouseDown(with e:NSEvent){if editing == nil {menuHere()}}
    override func keyDown(with event:NSEvent){
        if event.keyCode == 36 {edit(shown.count)} else {super.keyDown(with:event)}
    }
}
