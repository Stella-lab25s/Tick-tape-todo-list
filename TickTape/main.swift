import AppKit
class Panel:NSWindow {
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?) -> NSRect {
        if let v = contentView?.subviews.first as? Receipt, v.moving || v.placementArea != nil {return frameRect}
        return super.constrainFrameRect(frameRect,to:screen)
    }
    override func sendEvent(_ event:NSEvent){
        if event.type == .scrollWheel,abs(event.scrollingDeltaY)>abs(event.scrollingDeltaX),
           let v = contentView?.subviews.first as? Receipt,v.editing != nil {
            v.scrollList(event);return
        }
        super.sendEvent(event)
    }
    override var canBecomeKey:Bool {true}
    override var canBecomeMain:Bool {true}
}
extension Receipt {
    func menuHere(){
        busy = true;delay?.invalidate()
        let m = NSMenu()
        func item(_ s:String,_ id:String,_ checked:Bool = false){
            let a = m.addItem(withTitle:s,action:#selector(action(_:)),keyEquivalent:"")
            a.target = self;a.representedObject = id;a.state = checked ? .on:.off
        }
        item("新增待办   ⌘N","new")
        if !db.history.isEmpty {item("撤销上一步   ⌘Z","undo")}
        if !db.redoHistory.isEmpty {item("重做上一步   ⌘Y","redo")}
        m.addItem(.separator())
        for (key,title) in [("auto","跟随系统"),("light","热敏白"),("dark","碳墨黑")] {item(title,key,(prefs.string(forKey:"theme") ?? "auto")==key)}
        let fontMenu = NSMenu()
        m.addItem(withTitle:"待办字体",action:nil,keyEquivalent:"").submenu = fontMenu
        for (key,title) in typePairs {
            let entry = fontMenu.addItem(withTitle:title,action:#selector(action(_:)),keyEquivalent:"")
            entry.target = self;entry.representedObject = "type-"+key
            entry.state = bodyStyle == key ? .on:.off
        }
        let sizes = NSMenu()
        m.addItem(withTitle:"小票尺寸",action:nil,keyEquivalent:"").submenu = sizes
        for (title,width,active) in [("紧凑",250,compact),("标准",300,!compact && !spacious),("宽松",390,spacious)] {
            let entry = sizes.addItem(withTitle:title,action:#selector(action(_:)),keyEquivalent:"")
            entry.target = self
            entry.representedObject = "size-"+String(width)
            entry.state = active ? .on:.off
        }
        item("自动调节高度","autoHeight",customHeight == 0)
        item("恢复默认尺寸","resetSize")
        item("始终置顶","float",prefs.bool(forKey:"float"))
        item("贴边后仅点击展开","clickOnly",prefs.bool(forKey:"clickOnly"))
        if NSScreen.screens.count > 1 {
            let displays = NSMenu()
            m.addItem(withTitle:"移到显示器",action:nil,keyEquivalent:"").submenu = displays
            for (i,d) in NSScreen.screens.enumerated() {
                let entry = displays.addItem(withTitle:"\(i+1) · "+d.localizedName,action:#selector(moveDisplay(_:)),keyEquivalent:"")
                entry.target = self
                entry.representedObject = d
                entry.state = d == window?.screen ? .on : .off
            }
        }
        if side != 0 {item("移回桌面中央","center")}
        m.addItem(.separator())
        let options = NSMenu()
        m.addItem(withTitle:"通知纸签",action:nil,keyEquivalent:"").submenu = options
        func option(_ title:String,_ key:String,_ on:Bool){
            let a = options.addItem(withTitle:title,action:#selector(action(_:)),keyEquivalent:"")
            a.target = self;a.representedObject = key;a.state = on ? .on:.off
        }
        for (key,title) in screenPositions {option(title,"place-"+key,placement==key)}
        options.addItem(.separator())
        for (key,title) in [("auto","跟随小票 · 自动"),("top","优先上方"),("bottom","优先下方"),("left","优先左侧"),("right","优先右侧")] {
            option(title,"place-"+key,placement==key)
        }
        options.addItem(.separator())
        for n in [8,12,20,0] {option(n==0 ? "点击后关闭":"停留 "+String(n)+" 秒","seconds-"+String(n),noticeSeconds==Double(n))}
        options.addItem(.separator())
        option("预览通知纸签","previewNotice",false)
        item("允许本机 Skill 新增待办","pauseInbox",!prefs.bool(forKey:"pauseInbox"))
        item("打开本地数据与归档","files")
        if db.cloud == nil {item("选择云同步文件夹…","cloud")}
        else {item("立即同步","sync");item("停止文件夹同步","stop")}
        m.addItem(.separator());item("退出 Tick Tape   ⌘Q","quit")
        m.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
        busy = false;checkExit()
    }
    @objc func moveDisplay(_ sender:NSMenuItem){
        guard let d = sender.representedObject as? NSScreen, NSScreen.screens.contains(d), let w = window else{return}
        let area = d.visibleFrame
        folded = false
        let f = w.frame
        settle(f.offsetBy(dx:area.midX-f.midX,dy:area.midY-f.midY),in:area,duration:0.46)
        w.makeKeyAndOrderFront(nil)
    }
    @objc func action(_ sender:NSMenuItem){
        guard let key = sender.representedObject as? String else{return}
        if key.hasPrefix("size-"),let width = Double(key.dropFirst(5)){
            changeSize(width);return
        }
        if key.hasPrefix("type-"){rollFont(String(key.dropFirst(5)));return}
        if key.hasPrefix("place-"){prefs.set(String(key.dropFirst(6)),forKey:"noticeAnchor");repositionNotice();return}
        if key.hasPrefix("seconds-"),let n = Int(key.dropFirst(8)){prefs.set(n,forKey:"noticeSeconds");resumeNotice();return}
        switch key {
        case "previewNotice":
            notifyAdded([TaskRow(text:"通知纸签预览",time:"15:00"),TaskRow(text:"整理本周灵感素材"),TaskRow(text:"核对设计稿",time:"17:30")],preview:true);unread = false;return
        case "auto","light","dark":prefs.set(key,forKey:"theme")
        case "sans","float","clickOnly","pauseInbox":
            prefs.set(!prefs.bool(forKey:key),forKey:key)
            window?.level = prefs.bool(forKey:"float") ? .floating:.normal
        case "new":
            // Leave AppKit menu tracking before starting the input transition.
            DispatchQueue.main.async { [weak self] in self?.newTask() }
            return
        case "undo":undoTask();return
        case "redo":redoTask();return
        case "autoHeight":customHeight = 0;storeSize()
        case "resetSize":changeSize(300);return
        case "center":side = 0;prefs.set(0,forKey:"side");unfold();window?.center();remember()
        case "quit":NSApp.terminate(nil)
        case "cloud":
            let p = NSOpenPanel();p.canChooseFiles = false;p.canChooseDirectories = true;p.canCreateDirectories = true
            p.message = "请选择私人 iCloud Drive 或其他云盘目录。任务将以明文 JSON 存入 TickTape-Sync。"
            if p.runModal() == .OK,let u = p.url {prefs.set(u.path,forKey:"cloud");db.sync();refresh()}
        case "sync":db.sync();refresh()
        case "stop":prefs.removeObject(forKey:"cloud");db.save()
        case "files":NSWorkspace.shared.open(db.folder)
        default:break
        }
        refresh()
    }
    @objc func newTask(){if editing == nil {endRowMotion();unfold();edit(shown.count)}}
    @objc func undoTask(){applyHistory(redo:false)}
    @objc func redoTask(){applyHistory(redo:true)}
    private func applyHistory(redo:Bool){
        if editing != nil {
            guard let editor = window?.firstResponder as? NSTextView,let manager = editor.undoManager else{return}
            if redo {manager.redo()} else {manager.undo()}
            return
        }
        guard let a = db.historyTarget(redo:redo) else{return}
        // Only offer Redo for a restored deletion, never for an undone addition.
        let wasDeletion = redo ? a.count+1 == db.record.active.count : a.count == db.record.active.count+1
        defer {setFooter(wasDeletion ? (redo ? .undo:.redo):nil)}
        if let m = motion,!m.adding,a.map({$0.id}) == shown.map({$0.id}) {
            animateChange(a,at:m.index,adding:true,undo:true);return
        }
        endRowMotion()
        if a.count == shown.count+1 {
            let ids = Set(shown.map{$0.id})
            if let i = a.firstIndex(where:{!ids.contains($0.id)}) {
                animateChange(a,at:i,adding:true,undo:true);return
            }
        }
        if redo && a.count+1 == shown.count {
            let ids = Set(a.map{$0.id})
            if let i = shown.firstIndex(where:{!ids.contains($0.id)}) {
                animateChange(a,at:i,adding:false,undo:true);return
            }
        }
        db.change(a,undo:true);refresh()
    }
}
class App:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var win:Panel!
    var v:Receipt!
    var status:NSStatusItem!
    let demo = CommandLine.arguments.contains("--preview")
    func applicationDidFinishLaunching(_ n:Notification){
        for name in ["SpecialElite","1942"] {
            if let url = Bundle.main.url(forResource:name,withExtension:"ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
            }
        }
        let root = demo ? fm.temporaryDirectory.appendingPathComponent(UUID().uuidString):fm.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("TickTape")
        let db = Store(root)
        if demo {
            db.change(zip(["整理 UI 灵感板","回复邮件","修改首页","取快递","AI资料梳理"],["09:00","10:30","14:00","17:30","19:00"]).enumerated().map{TaskRow(text:$0.element.0,time:$0.element.1,done:$0.offset<2)})
        } else {db.sync()}
        win = Panel(contentRect:R(x:0,y:0,width:348,height:540),styleMask:.borderless,backing:.buffered,defer:false)
        win.isOpaque = false;win.backgroundColor = .clear;win.hasShadow = false;win.isReleasedWhenClosed = false
        win.level = prefs.bool(forKey:"float") ? .floating:.normal
        win.acceptsMouseMovedEvents = true;win.delegate = self
        let host = NSView(frame:win.contentLayoutRect)
        host.wantsLayer = true;host.layer?.masksToBounds = true
        win.contentView = host
        v = Receipt(db);v.frame = host.bounds;v.autoresizingMask = [.width,.height]
        v.wantsLayer = true;host.addSubview(v)
        if demo {v.paperWidth = 300;v.customHeight = 0}
        win.center();win.isMovableByWindowBackground = false
        if !demo,let saved = prefs.string(forKey:"frame") {
            win.setFrame(NSRectFromString(saved),display:false);v.side = prefs.integer(forKey:"side");v.folded = v.side != 0
        }
        v.refresh()
        let bar = NSMenu()
        let appMenu = NSMenu()
        bar.addItem(withTitle:"Tick Tape",action:nil,keyEquivalent:"").submenu = appMenu
        appMenu.addItem(withTitle:"退出",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let m = NSMenu(title:"编辑")
        bar.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu = m
        m.addItem(withTitle:"新增",action:#selector(Receipt.newTask),keyEquivalent:"n").target = v
        m.addItem(withTitle:"撤销",action:#selector(Receipt.undoTask),keyEquivalent:"z").target = v
        m.addItem(withTitle:"重做",action:#selector(Receipt.redoTask),keyEquivalent:"y").target = v
        for (t,a,k) in [("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {m.addItem(withTitle:t,action:NSSelectorFromString(a),keyEquivalent:k)}
        NSApp.mainMenu = bar
        if !demo {v.restoreDrafts()}
        if demo {
            let img = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:img)
            try! img.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickPreview.png"))
            precondition(NSFont(name:"1942report",size:12) != nil && NSFont(name:"SpecialElite-Regular",size:22) != nil)
            for stats in [["00 / 10","10","0%"],["01 / 10","09","10%"],["10 / 10","00","100%"],["09 / 10","01","90%"]] {
                _ = v.updateStats(stats)
                precondition(v.counter == stats)
            }
            let payload = Data(#"{"request":"one","tasks":[{"title":"本地单条"}]}"#.utf8)
            let batch = Data(#"{"request":"two","tasks":[{"title":"Review 今日设计稿","time":"08:30"},{"title":"批量乙"}]}"#.utf8)
            v.side = 1;v.folded = true;v.resize()
            precondition(receive(payload,v)=="ADDED 1" && receive(payload,v)=="DUPLICATE")
            precondition(v.notice?.isVisible == true && v.unread)
            let testScreen = R(x:0,y:0,width:1440,height:900)
            let anchor = R(x:1080,y:180,width:348,height:510)
            for (k,_) in screenPositions {
                let fixed = v.noticeRect(near:anchor,within:testScreen,preference:k)
                precondition(v.closestAnchor(fixed,within:testScreen) == k)
                let delta = v.noticeOffset(fixed,near:anchor,preference:k)
                if k.contains("s") {precondition(delta.y < 0 && delta.x == 0)}
                else if k.contains("n") {precondition(delta.y > 0 && delta.x == 0)}
                else {precondition(delta.y == 0 && (k == "w" ? delta.x < 0:delta.x > 0))}
                precondition(testScreen.contains(fixed) && fixed == v.noticeRect(near:.zero,within:testScreen,preference:k))
            }
            v.holdNotice();precondition(v.noticeTimer == nil)
            v.resumeNotice();precondition(v.noticeSeconds == 0 || v.noticeTimer != nil)
            v.folded = false
            precondition(v.noticeRect(near:anchor,within:testScreen,preference:"auto").minY > anchor.maxY)
            precondition(v.noticeRect(near:anchor,within:testScreen,preference:"left").maxX < anchor.minX)
            v.dismissNotice();v.unread = false;v.folded = false;v.side = 0;v.resize()
            precondition(receive(batch,v)=="ADDED 2" && db.record.active.count == 8)
            let slip = v.notice!.contentView!
            let shot = slip.bitmapImageRepForCachingDisplay(in:slip.bounds)!
            slip.cacheDisplay(in:slip.bounds,to:shot)
            try! shot.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickNotice.png"))
            RunLoop.main.run(until:Date().addingTimeInterval(0.38))
            let list = slip as! Notice
            list.expandBatch()
            list.collapseBatch()
            precondition(!list.expanded && v.notice?.contentView === list && list.frames.isEmpty)
            list.expandBatch()
            precondition(list.frames.count == 2 && v.noticeTimer == nil && list.imported.first?.time == "08:30")
            precondition(list.row(at:.init(x:50,y:100)) == 0)
            let snapshot = list.bitmapImageRepForCachingDisplay(in:list.bounds)!
            list.cacheDisplay(in:list.bounds,to:snapshot)
            try! snapshot.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickBatch.png"))
            v.notifyAdded([TaskRow(text:"下一批")])
            precondition(v.notice?.contentView === list && v.queued.count == 1)
            v.dismissNotice()
            precondition((v.notice?.contentView as? Notice)?.imported.first?.text == "下一批" && v.queued.isEmpty)
            v.dismissNotice()
            v.notifyAdded((1...20).map{TaskRow(text:"长标题测试 第 \($0) 项 待办内容换行测试",time:"12:00")})
            let large = v.notice!.contentView as! Notice
            large.expandBatch()
            precondition(large.overflow>0)
            large.scroll = large.overflow
            precondition(large.row(at:.init(x:50,y:large.listRect.maxY-8)) == 19)
            v.dismissNotice()
            v.notifyAdded([TaskRow(text:"预览甲"),TaskRow(text:"预览乙")],preview:true)
            RunLoop.main.run(until:Date().addingTimeInterval(0.38))
            let preview = v.notice!.contentView as! Notice
            for n in 1...3 {
                let click = NSEvent.mouseEvent(with:.leftMouseUp,location:NSPoint(x:60,y:60),modifierFlags:[],timestamp:0,windowNumber:v.notice!.windowNumber,context:nil,eventNumber:n,clickCount:1,pressure:0)!
                preview.mouseDown(with:click)
                preview.mouseUp(with:click)
                RunLoop.main.run(until:Date().addingTimeInterval(0.35))
                if n == 1 {precondition(preview.expanded)}
                if n == 2 {precondition(!preview.expanded && preview.returnedToSummary)}
            }
            precondition(v.notice == nil)
            print("Preview 3 clicks and 8 anchors PASS")
            precondition(receive(Data(#"{"request":"bad","tasks":[{"title":"拒绝","time":"28:00"}]}"#.utf8),v)=="INVALID")
            v.undoTask();v.undoTask()
            precondition(db.record.active.count == 5)
            v.mark(2)
            RunLoop.main.run(until:Date().addingTimeInterval(0.51))
            precondition(v.marks.isEmpty && v.shown[2].done)
            v.undoTask()
            v.hover = 2
            let addItem = NSMenuItem()
            addItem.representedObject = "new"
            v.action(addItem)
            RunLoop.main.run(until:Date().addingTimeInterval(0.08))
            precondition(v.editing == v.shown.count && v.name.currentEditor() != nil)
            let focus = v.name.currentEditor(),frame = v.name.frame
            v.name.stringValue = "新增草稿"
            let fresh = Data(#"{"request":"during-new","tasks":[{"title":"第一项"},{"title":"第二项"}]}"#.utf8)
            precondition(receive(fresh,v)=="ADDED 2" && receive(fresh,v)=="DUPLICATE")
            precondition(v.name.currentEditor() === focus && v.name.frame == frame && v.editing == v.shown.count)
            precondition(v.name.stringValue == "新增草稿" && db.record.active.last?.text == "第二项")
            v.dismissNotice();v.name.stringValue = ""
            RunLoop.main.run(until:Date().addingTimeInterval(0.5))
            precondition(v.inkTimer == nil)
            v.cacheDisplay(in:v.bounds,to:img)
            try! img.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickEditing.png"))
            v.finish(false);v.undoTask()
            v.edit(1,true)
            let timeEditor = v.time.currentEditor(),pos = v.offset
            v.time.stringValue = "19:0"
            let single = Data(#"{"request":"during-edit","tasks":[{"title":"编辑时推送"}]}"#.utf8)
            precondition(receive(single,v)=="ADDED 1" && v.time.currentEditor() === timeEditor)
            precondition(v.offset == pos && v.time.stringValue == "19:0" && v.editing == 1)
            v.time.stringValue = "19:00"
            precondition(v.finish() && db.record.active[1].time == "19:00" && db.record.active.last?.text == "编辑时推送")
            v.dismissNotice();v.undoTask();v.undoTask()
            v.appearance = NSAppearance(named:.darkAqua)
            v.needsDisplay = true
            v.cacheDisplay(in:v.bounds,to:img)
            try! img.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickDark.png"))
            v.edit(2);v.name.stringValue = "修改首页配色";v.time.stringValue = "14:30"
            precondition(v.finish() && db.record.active[2].time == "14:30")
            v.undoTask();precondition(db.record.active[2].text == "修改首页")
            v.newTask();v.name.stringValue = "长文本需要在窗口中换行测试长文本需要在窗口中换行"
            precondition(v.finish())
            RunLoop.main.run(until:Date().addingTimeInterval(0.5))
            precondition(v.motion == nil && v.heights.last == 66)
            let old = v.shown
            var fewer = old;fewer.remove(at:2)
            v.animateChange(fewer,at:2,adding:false)
            precondition(db.record.active.count == fewer.count)
            RunLoop.main.run(until:Date().addingTimeInterval(0.44))
            precondition(v.motion == nil && v.shown.map{$0.id} == fewer.map{$0.id})
            v.undoTask();precondition(v.shown.map{$0.id} == old.map{$0.id});v.endRowMotion()
            v.animateChange(fewer,at:2,adding:false)
            v.undoTask();precondition(v.motion?.adding != false && v.shown.count == old.count && v.heights[2] == v.rowHeight(old[2]))
            v.edit(2);v.name.stringValue = "修改 Desktop Product Review (Version 2026) 英文设计说明";v.time.stringValue = ""
            precondition(v.finish())
            v.mark(2)
            RunLoop.main.run(until:Date().addingTimeInterval(0.56))
            precondition(v.fragments(v.shown[2],v.rect(2),v.ink).count == 2)
            let multi = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:multi)
            try! multi.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickMulti.png"))
            v.undoTask();v.undoTask()
            win.orderFront(nil)
            v.customHeight = 540;v.refresh();v.offset = 0
            v.newTask()
            v.name.stringValue = "草稿检查"
            let fixed = v.name.frame
            let before = v.shown.count
            func wheel(_ delta:Int32){
                let cg = CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:1,wheel1:delta,wheel2:0,wheel3:0)!
                win.sendEvent(NSEvent(cgEvent:cg)!)
            }
            wheel(-800)
            RunLoop.main.run(until:Date().addingTimeInterval(0.18))
            precondition(v.offset>0 && v.name.frame == fixed && v.editing == before)
            wheel(800)
            RunLoop.main.run(until:Date().addingTimeInterval(0.65))
            precondition(v.offset == 0 && v.glide == nil && v.name.stringValue == "草稿检查")
            wheel(-800)
            RunLoop.main.run(until:Date().addingTimeInterval(0.65))
            precondition(v.offset == v.maxScroll && v.glide == nil)
            win.makeFirstResponder(v.time)
            let field = v.time.currentEditor() as! NSTextView
            for ch in "1900" {field.insertText(String(ch),replacementRange:field.selectedRange())}
            precondition(field.string == "19:00")
            precondition(v.finish() && db.record.active.last?.time == "19:00")
            RunLoop.main.run(until:Date().addingTimeInterval(0.6))
            precondition(v.clockStart == nil && v.inkTimer == nil)
            v.undoTask()
            precondition(db.record.active.count == before)
            let original = v.shown
            v.edit(0)
            v.name.stringValue = "保持草稿"
            v.edit(1)
            precondition(v.drafts[original[0].id]?.text == "保持草稿" && db.record.active == original)
            v.edit(0)
            precondition(v.name.stringValue == "保持草稿")
            precondition(v.time.placeholderAttributedString!.size().width+6 < v.time.frame.width)
            let editorFrame = v.name.frame
            precondition(v.actionRect.midY == v.rect(0).midY)
            let activeEditor = v.name.currentEditor()
            v.matchDraft(original[1].text+"！")
            precondition(v.duplicate == 1)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                var crossed = false
                for phase in 0..<8 {
                    v.offset = phase.isMultiple(of:2) ? v.maxScroll:0
                    for _ in 0..<8 {
                        let last = v.actionRect.midY
                        v.followEditor(1.0/60)
                        let y = v.actionRect.midY
                        crossed = crossed || (y>v.top+30 && y<v.viewport.maxY)
                        precondition(abs(y-last)<(v.viewport.height+9)*0.25)
                        precondition(v.name.alphaValue == 1 && v.time.alphaValue == 1)
                        precondition(v.name.currentEditor() === activeEditor)
                    }
                }
                precondition(crossed && v.lift>0)
                v.followEditor()
            }
            v.offset = 0
            wheel(120)
            RunLoop.main.run(until:Date().addingTimeInterval(0.065))
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {precondition(v.offset < -12)}
            wheel(-800)
            RunLoop.main.run(until:Date().addingTimeInterval(0.75))
            precondition(v.offset == v.maxScroll && v.glide == nil && v.actionRect.midY == v.sheet.maxY-231)
            precondition(v.name.currentEditor() === activeEditor && v.editorDocked)
            wheel(800)
            RunLoop.main.run(until:Date().addingTimeInterval(0.8))
            precondition(v.glide == nil && v.name.frame == editorFrame && !v.editorDocked)
            precondition(v.name.currentEditor() === activeEditor && v.name.alphaValue == 1)
            precondition(v.editing == 0 && v.name.stringValue == "保持草稿")
            precondition(v.lift == 0 && v.rebound == nil)
            v.finish(false)
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                for sign:CGFloat in [-1,1] {
                    let edge = sign<0 ? 0:v.maxScroll
                    v.offset = edge;v.pushScroll(sign*180)
                    let start = v.lastFrame
                    var peak:CGFloat = 0,returnPeak:CGFloat = 0,previousDistance = CGFloat.infinity, crossings = 0
                    for tick in 1...40 {
                        if v.glide == nil {break}
                        v.advanceScroll(start+Double(tick)/60)
                        if v.rebound != nil {
                            let distance = (v.offset-edge)*sign
                            if distance*previousDistance < 0 {crossings += 1}
                            previousDistance = distance
                        }
                        peak = max(peak,(v.offset-edge)*sign)
                        returnPeak = max(returnPeak,(edge-v.offset)*sign)
                    }
                    precondition(peak>12 && crossings == 1 && returnPeak>0 && returnPeak<peak*0.15 && v.offset == edge && v.glide == nil)
                }
            }
            v.removeRow(0);v.endRowMotion()
            func clickFooter(){
                let position = v.convert(NSPoint(x:v.undoRect.midX,y:v.undoRect.midY),to:nil)
                let click = NSEvent.mouseEvent(with:.leftMouseDown,location:position,modifierFlags:[],timestamp:0,windowNumber:win.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
                v.mouseDown(with:click)
            }
            precondition(v.footerAction == .undo)
            clickFooter()
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                precondition(v.motion?.restoring == true && v.heights[0]<v.rowHeight(original[0]))
            }
            RunLoop.main.run(until:Date().addingTimeInterval(0.45))
            precondition(v.motion == nil && v.heights == original.map(v.rowHeight))
            precondition(v.shown.map{$0.id} == original.map{$0.id} && v.footerAction == .redo)
            clickFooter()
            precondition(v.footerAction == .undo && db.record.active.count == original.count-1)
            RunLoop.main.run(until:Date().addingTimeInterval(0.48))
            clickFooter()
            RunLoop.main.run(until:Date().addingTimeInterval(0.48))
            precondition(v.footerAction == .redo && v.footerStart == nil && v.inkTimer == nil)
            precondition(v.shown.map{$0.id} == original.map{$0.id})
            v.undoTimer?.fire()
            RunLoop.main.run(until:Date().addingTimeInterval(0.36))
            precondition(v.footerAction == nil && v.footerStart == nil && v.undoTimer == nil && v.inkTimer == nil)
            clickFooter()
            precondition(v.shown.count == original.count && db.redoHistory.count == 1)
            print("Footer undo-redo-undo and expiry PASS")
            func shortcut(_ key:String){
                let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.command,timestamp:0,windowNumber:win.windowNumber,context:nil,characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:key == "y" ? 16:6)!
                precondition(bar.performKeyEquivalent(with:event))
            }
            shortcut("y")
            precondition(db.record.active.count == original.count-1)
            shortcut("z");v.endRowMotion()
            precondition(v.shown.map{$0.id} == original.map{$0.id})
            v.edit(0)
            let typing = v.name.currentEditor() as! NSTextView
            let savedText = typing.string
            typing.insertText("输入测试",replacementRange:NSRange(location:0,length:(savedText as NSString).length))
            typing.breakUndoCoalescing()
            RunLoop.main.run(until:Date().addingTimeInterval(0.06))
            shortcut("z");precondition(typing.string == savedText)
            shortcut("y");precondition(typing.string == "输入测试" && db.redoHistory.count == 1)
            v.finish(false)
            print("Cmd-Z and Cmd-Y list and text PASS")
            print("Draft, queue, undo, scroll and time PASS")
            for width in [240.0,520.0,300.0] {
                v.paperWidth = width;v.customHeight = 540;v.refresh()
                precondition(v.sheet.width == 300 && abs(v.frame.width - v.zoom*348)<1 && abs(v.frame.height-min(v.screen.height,v.zoom*540))<2)
                if width == 520 {
                    v.mark(2);v.mark(3);v.mark(4)
                    RunLoop.main.run(until:Date().addingTimeInterval(0.52))
                    precondition(v.marks.isEmpty)
                    v.undoTask();v.undoTask();v.undoTask()
                    v.side = -1;v.resize();v.slide(closing:true)
                    RunLoop.main.run(until:Date().addingTimeInterval(0.48))
                    precondition(v.folded)
                    v.unfold()
                    RunLoop.main.run(until:Date().addingTimeInterval(0.58))
                    precondition(!v.folded && !v.transitioning)
                    v.side = 0
                }
                v.edit(2);precondition(v.name.frame.maxX < v.time.frame.minX);v.finish(false)
            }
            v.side = 1;v.folded = true;v.resize()
            precondition(win.frame.width == 34)
            let tag = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:tag)
            try! tag.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"/tmp/TickTag.png"))
            v.unfold();precondition(win.frame.width == 348)
            precondition(v.snapEdge(R(x:200,y:370,width:348,height:530),in:testScreen) == Receipt.topEdge)
            precondition(v.snapEdge(anchor,in:testScreen) == 1)
            precondition(v.snapEdge(R(x:200,y:110,width:348,height:530),in:testScreen) == 0)
            func verifySlide(_ closing:Bool) {
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {return}
                let animation = v.layer!.animation(forKey:"slide") as! CABasicAnimation
                let distance = abs((animation.toValue as! NSNumber).doubleValue-(animation.fromValue as! NSNumber).doubleValue)
                let scale = v.atTop ? v.frame.height/v.bounds.height:v.frame.width/v.bounds.width
                let reference = (v.bounds.width-53)*v.frame.width/v.bounds.width/(closing ? 0.32:0.45)
                precondition(abs(distance*scale/animation.duration-reference)<0.01)
                if v.atTop {
                    precondition(host.subviews.contains{$0 is TopTabOverlay})
                    precondition(v.layer?.animation(forKey:"topFade") != nil)
                }
                RunLoop.main.run(until:Date().addingTimeInterval(animation.duration+0.15))
                precondition(!host.subviews.contains{$0 is TopTabOverlay} && v.layer?.animation(forKey:"topFade") == nil)
                precondition(!v.transitioning)
            }
            for side in [-1,1,Receipt.topEdge] {
                RunLoop.main.run(until:Date().addingTimeInterval(0.58))
                precondition(!v.transitioning)
                if side == Receipt.topEdge {win.center()}
                v.side = side;v.resize()
                let prior = win.frame
                v.slide(closing:true)
                verifySlide(true)
                precondition(v.folded && win.frame.size == v.tabSize)
                if v.atTop {
                    precondition(win.frame.maxY == v.screen.maxY && abs(win.frame.midX-prior.midX)<=1)
                    for dark in [false,true] {
                        v.appearance = NSAppearance(named:dark ? .darkAqua:.aqua)
                        v.unread = dark
                        let img = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
                        v.cacheDisplay(in:v.bounds,to:img)
                        try! img.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:dark ? "/tmp/TickTopDark.png":"/tmp/TickTopLight.png"))
                    }
                }
                v.unfold()
                verifySlide(false)
                precondition(abs(win.frame.midX-prior.midX)<=1 && !v.unread)
            }
            RunLoop.main.run(until:Date().addingTimeInterval(0.6))
            let unchanged = db.record.active
            v.edit(0);v.name.stringValue = "旧事项未保存修改"
            v.edit(v.shown.count);v.name.stringValue = "仅草稿";v.time.stringValue = "19:"
            RunLoop.main.run(until:Date().addingTimeInterval(0.55))
            precondition(v.draftTimer == nil && fm.fileExists(atPath:root.appendingPathComponent("drafts.json").path))
            v.time.stringValue = "19:0"
            precondition(v.flushDrafts())
            v.removeFromSuperview()
            let reload = Store(root)
            v = Receipt(reload);host.addSubview(v);v.refresh();v.restoreDrafts()
            precondition(v.editing == unchanged.count && v.name.stringValue == "仅草稿" && v.time.stringValue == "19:0")
            precondition(reload.record.active == unchanged)
            v.finish(false);v.edit(0)
            precondition(v.name.stringValue == "旧事项未保存修改")
            v.finish(false)
            precondition(!fm.fileExists(atPath:root.appendingPathComponent("drafts.json").path))
            precondition(reload.record.active == unchanged)
            print("Draft reload and single return PASS")
            for width in 240...520 {
                v.paperWidth = CGFloat(width)
                if v.statsOpacity > 0 {precondition(v.sheet.maxY-148-(v.addY+55) >= 24)}
                if v.headerOpacity+v.columnOpacity > 0 {precondition(abs(v.dateOffset-105) >= 10)}
                precondition(v.top-10-v.sheet.minY-v.dateOffset >= 20)
            }
            print("281 layout widths PASS")
            v.changeSize(250)
            RunLoop.main.run(until:Date().addingTimeInterval(0.45))
            precondition(v.detail == 0 && v.changeTimer == nil)
            v.changeSize(390)
            RunLoop.main.run(until:Date().addingTimeInterval(0.45))
            precondition(v.columns == 1 && v.changeTimer == nil)
            v.rollFont(bodyStyle == "book" ? "modern":"book")
            RunLoop.main.run(until:Date().addingTimeInterval(0.42))
            precondition(v.oldRuns.isEmpty && v.dials.isEmpty && v.changeTimer == nil && v.rollProgress == 1)
            v.paperWidth = 300
            print("Size and font transitions PASS")
            if NSScreen.screens.count > 1 {
                v.folded = false
                for display in NSScreen.screens + [NSScreen.screens[0]] {
                    let area = display.visibleFrame
                    let f = R(x:area.midX-174,y:area.minY-400,width:348,height:540)
                    v.settle(f,in:area,duration:0.24)
                    RunLoop.main.run(until:Date().addingTimeInterval(0.36))
                    precondition(area.contains(win.frame) && !v.folded && v.side == 0 && win.screen == display)
                    v.moving = true
                    v.origin = win.frame.origin
                    v.start = NSPoint(x:win.frame.midX,y:win.frame.maxY-40)
                    for point in [NSPoint(x:area.minX+1,y:area.maxY-1),NSPoint(x:area.maxX-1,y:area.minY+1)] {
                        v.dragReceipt(to:point)
                        precondition(win.frame.intersects(area))
                        v.placeReceipt(win.frame,in:area,snap:false)
                        precondition(area.contains(win.frame))
                    }
                    v.moving = false
                    print("Display placement PASS",win.frame)
                }
            }
            for lower in NSScreen.screens {
                for upper in NSScreen.screens where upper.frame.minY == lower.frame.maxY {
                    let x = (max(lower.frame.minX,upper.frame.minX)+min(lower.frame.maxX,upper.frame.maxX))/2
                    let seam = lower.frame.maxY
                    guard lower.frame.contains(NSPoint(x:x,y:seam-1)),upper.frame.contains(NSPoint(x:x,y:seam+1)) else {continue}
                    v.moving = true
                    v.start = NSPoint(x:x,y:seam-80)
                    v.origin = NSPoint(x:x-win.frame.width/2,y:v.start.y+40-win.frame.height)
                    for dy in Array(stride(from:-80,through:100,by:5))+Array(stride(from:100,through:-80,by:-5)) {
                        v.dragReceipt(to:NSPoint(x:x,y:seam+CGFloat(dy)))
                        if dy <= 0 {precondition(win.frame.maxY <= lower.visibleFrame.maxY+1)}
                        if dy >= 64 {precondition(abs(win.frame.maxY-seam-CGFloat(dy)-40)<=1)}
                    }
                    v.start.y = seam+100
                    v.origin.y = v.start.y+40-win.frame.height
                    var previousY = v.start.y+40
                    for dy in Array(stride(from:100,through:-150,by:-5))+Array(stride(from:-150,through:100,by:5)) {
                        v.dragReceipt(to:NSPoint(x:x,y:seam+CGFloat(dy)))
                        precondition(abs(win.frame.maxY-previousY)<=8)
                        previousY = win.frame.maxY
                    }
                    v.moving = false
                    print("Vertical seam continuity PASS")
                    let area = lower.visibleFrame
                    func beginDrag(_ grip:CGFloat) {
                        v.delay?.invalidate()
                        v.placeReceipt(R(x:x-174,y:area.maxY-win.frame.height-85,width:348,height:win.frame.height),in:area,snap:false)
                        v.start = NSPoint(x:win.frame.midX,y:win.frame.maxY-grip)
                        v.origin = win.frame.origin
                        v.moving = true
                        v.crossedSeam = false
                    }
                    for (grip,gap,steps) in [(40.0,0.0,25),(85.0,12.0,3),(53.0,-18.0,9)] {
                        beginDrag(grip)
                        let end = NSPoint(x:x+21,y:area.maxY-grip-gap)
                        for n in 1...steps {
                            let u = CGFloat(n)/CGFloat(steps)
                            v.dragReceipt(to:NSPoint(x:x+21*u,y:v.start.y+(end.y-v.start.y)*u))
                        }
                        v.finishReceiptDrag(at:end)
                        verifySlide(true)
                        precondition(v.folded && v.atTop && win.frame.maxY == area.maxY)
                        v.unfold()
                        verifySlide(false)
                        precondition(!v.folded && win.screen == lower)
                        print("Top fold and reopen PASS",grip,gap)
                    }
                    for y in [area.maxY-40-16,seam+6,seam+100,area.maxY-40] {
                        beginDrag(40)
                        if y == area.maxY-40 {v.dragReceipt(to:NSPoint(x:x,y:seam+80))}
                        v.finishReceiptDrag(at:NSPoint(x:x,y:y))
                        RunLoop.main.run(until:Date().addingTimeInterval(0.4))
                        precondition(!v.folded && !v.transitioning && v.side == 0)
                        precondition(win.screen == (y == seam+100 ? upper:lower))
                    }
                    print("Near edge, overshoot, crossing, reversal PASS")
                }
            }
            print("Preview tests PASS")
            exit(0)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(displaysChanged),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        listen(v)
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"checklist",accessibilityDescription:"Tick Tape")
        status.button?.target = self;status.button?.action = #selector(show)
        status.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        win.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        Timer.scheduledTimer(withTimeInterval:60,repeats:true){[weak self] _ in self?.maintain()}.tolerance = 5
        NotificationCenter.default.addObserver(self,selector:#selector(maintain),name:.NSCalendarDayChanged,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(maintain),name:NSWorkspace.didWakeNotification,object:nil)
    }
    @objc func displaysChanged(){
        guard !v.moving,!v.scaling,!v.transitioning else{return}
        v.cancelChange()
        v.resize()
        v.followEditor()
    }
    @objc func maintain(){
        guard v.motion == nil,!v.busy,!v.moving,!v.transitioning,!v.scaling,v.editing == nil,v.drag == nil else{return}
        let d = v.db
        if d.record.date != day() || d.cloud != nil || !d.warning.isEmpty {
            d.rollover();d.save();d.sync();v.refresh()
        }
    }
    @objc func show(){
        if NSApp.currentEvent?.type == .rightMouseUp {if v.editing == nil {v.menuHere()};return}
        v.unfold();win.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {show();return true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        guard v.flushDrafts() else{return .terminateCancel}
        v.remember();v.db.save();v.db.sync();return .terminateNow
    }
}
if CommandLine.arguments.contains("--add-json") {submit()}
if CommandLine.arguments.contains("--test") {
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let db = Store(root)
    db.change([TaskRow(text:"A"),TaskRow(text:"B",done:true)])
    db.change(Array(db.record.active.reversed()))
    precondition(db.record.active.first?.text=="B")
    db.change(db.historyTarget(redo:false)!,undo:true)
    db.change(db.historyTarget(redo:false)!,undo:true)
    precondition(db.record.active.isEmpty && db.redoHistory.count == 2)
    db.change(db.historyTarget(redo:true)!,undo:true)
    db.change(db.historyTarget(redo:true)!,undo:true)
    precondition(db.record.active.first?.text == "B" && db.redoHistory.isEmpty)
    db.change(db.historyTarget(redo:false)!,undo:true)
    db.change(db.record.active + [TaskRow(text:"branch")])
    precondition(db.redoHistory.isEmpty)
    db.change(db.historyTarget(redo:false)!,undo:true)
    db.record.date = "2025-01-01";db.save()
    let again = Store(root)
    precondition(again.record.active.map{$0.text} == ["A"] && fm.fileExists(atPath:root.appendingPathComponent("2025-01-01.json").path))
    var other = again.record;again.change([]);other.merge(again.record)
    precondition(other.active.isEmpty && clockText("9：05")=="09:05" && clockText("25:00")==nil)
    let replica = Store(root.appendingPathComponent("replica"))
    let sync = root.appendingPathComponent("sync")
    try! fm.createDirectory(at:sync,withIntermediateDirectories:true)
    again.syncRoot = sync;replica.syncRoot = sync
    again.change([TaskRow(text:"离线")]);again.sync()
    replica.sync();precondition(replica.record.active.first?.text=="离线")
    replica.change([]);replica.sync();again.sync();precondition(again.record.active.isEmpty)
    precondition(clockText("1900")=="19:00" && clockText("930")=="09:30" && clockText("０９０５")=="09:05" && clockText("2400")==nil && clockText("1560")==nil)
    print("PASS");exit(0)
}
let app = NSApplication.shared
let delegate = App()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
