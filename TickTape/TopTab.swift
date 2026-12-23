import AppKit

extension Receipt {
    // Persisted values -1 and 1 are the existing left and right edges.
    static let topEdge = 2
    static let topSize = NSSize(width:240,height:58)
    var atTop:Bool {side == Self.topEdge}
    var tabSize:NSSize {atTop ? Self.topSize:NSSize(width:34,height:80)}

    func snapEdge(_ frame:R,in area:R)->Int {
        let left = frame.minX-area.minX, right = area.maxX-frame.maxX
        let up = area.maxY-frame.maxY
        if up<=14 && up<=min(left,right) {return Self.topEdge}
        if left<=14 {return -1}
        return right<=14 ? 1:0
    }

    func drawTopTab(completed:Int,showStar:Bool? = nil){
        let tab = P()
        tab.move(to:.zero)
        tab.line(to:.init(x:240,y:0))
        let seam:CGFloat = 58
        for i in 0...48 {
            if i == 36 {
                tab.line(to:.init(x:seam+5,y:55))
                tab.curve(to:.init(x:seam-5,y:55),controlPoint1:.init(x:seam+5,y:48),controlPoint2:.init(x:seam-5,y:48))
                continue
            }
            if i == 37 {continue}
            tab.line(to:.init(x:240-5*CGFloat(i),y:i.isMultiple(of:2) ? 54:58))
        }
        tab.close()
        NSGraphicsContext.saveGraphicsState()
        tab.addClip()
        texture.draw(in:R(origin:.zero,size:Self.topSize),from:R(x:dark ? 890:190,y:485,width:452,height:109),
                     operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        NSGradient(starting:C.black.withAlphaComponent(0.15),ending:.clear)?
            .draw(in:R(x:0,y:0,width:240,height:7),angle:90)
        let quiet = ink.withAlphaComponent(0.68)
        quiet.setFill()
        for y in stride(from:5,through:47,by:6) {
            R(x:seam-0.5,y:CGFloat(y),width:1,height:3).fill()
        }
        let date = Date(),fmt = DateFormatter()
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.dateFormat = "EEE"
        label(fmt.string(from:date).uppercased(),29,17,mono(12,true),red,center:true)
        fmt.dateFormat = "MM.dd"
        label(fmt.string(from:date),29,35,mono(12),center:true)
        label("TICK TAPE",74,20,NSFont(name:"SpecialElite-Regular",size:16) ?? mono(15,true))
        let progress = shown.isEmpty ? 0:CGFloat(completed)/CGFloat(shown.count)
        let track = R(x:74,y:34,width:88,height:4)
        ink.withAlphaComponent(0.17).setFill();track.fill()
        red.setFill();R(x:74,y:34,width:88*progress,height:4).fill()
        let remaining = shown.count-completed
        label(String(format:"%02d",remaining),193,19,mono(remaining>99 ? 15:19,true),center:true)
        label("LEFT",193,36,mono(9),quiet,center:true)
        if showStar ?? unread {label("✦",222,25,.systemFont(ofSize:17),red,center:true)}
        else {line([.init(x:218,y:24),.init(x:222,y:28),.init(x:226,y:24)],quiet,1.5)}
        NSGraphicsContext.restoreGraphicsState()
    }
}

// Only the small ticket gets a second backing layer during the handoff.
final class TopTabOverlay:NSView {
    weak var receipt:Receipt?
    var showStar = false
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func draw(_ dirtyRect:NSRect){
        guard let receipt else{return}
        receipt.drawTopTab(completed:receipt.shown.filter{$0.done}.count,showStar:showStar)
    }
}

extension Receipt {
    func overlayTopTab(closing:Bool,duration:Double,hadStar:Bool)->TopTabOverlay? {
        guard let host = superview,let paperLayer = layer else{return nil}
        let size = Self.topSize
        let origin = NSPoint(x:round(host.bounds.midX-size.width/2),
                             y:host.isFlipped ? host.bounds.minY:host.bounds.maxY-size.height)
        let tab = TopTabOverlay(frame:R(origin:origin,size:size))
        tab.receipt = self;tab.showStar = closing ? unread:hadStar
        tab.wantsLayer = true
        host.addSubview(tab,positioned:.above,relativeTo:self)
        tab.displayIfNeeded()
        guard let ticket = tab.layer else {tab.removeFromSuperview();return nil}
        // The receipt keeps its original trajectory. Overlap only near the top edge.
        let span = min(0.22,duration*0.36)
        let start = CACurrentMediaTime() + (closing ? duration-span:0)
        func tween(_ layer:CALayer,_ path:String,_ from:Double,_ to:Double,_ key:String){
            let a = CABasicAnimation(keyPath:path)
            a.fromValue = closing ? from:to
            a.toValue = closing ? to:from
            a.beginTime = layer.convertTime(start,from:nil)
            a.duration = span
            a.timingFunction = CAMediaTimingFunction(name:.easeInEaseOut)
            a.fillMode = .both;a.isRemovedOnCompletion = false
            layer.add(a,forKey:key)
        }
        tween(paperLayer,"opacity",1,0,"topFade")
        tween(ticket,"opacity",0,1,"tabFade")
        tween(ticket,"transform.translation.y",ticket.superlayer?.isGeometryFlipped == true ? -9:9,0,"tabLift")
        tween(ticket,"transform.scale.x",1.045,1,"tabWidth")
        return tab
    }
}
