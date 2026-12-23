import AppKit

struct Incoming:Codable {
    struct Item:Codable {let title:String;let time:String?}
    let request:String
    let tasks:[Item]
    func validated()->[TaskRow]? {
        guard (1...20).contains(tasks.count),request.range(of:"^[a-zA-Z0-9_-]{1,80}$",options:.regularExpression) != nil else{return nil}
        var rows = [TaskRow]()
        for t in tasks {
            let title = t.title.trimmingCharacters(in:.whitespacesAndNewlines)
            guard (1...180).contains(title.count),title.rangeOfCharacter(from:.controlCharacters)==nil,
                  let time = clockText(t.time ?? ""),time == (t.time ?? "") else{return nil}
            rows.append(TaskRow(text:title,time:time,sourceKey:day()+"-"+request))
        }
        return rows
    }
}
let inboxName = "studio.ticktape.mac.add.v1" as CFString
private var receiver:CFMessagePort?
private weak var target:Receipt?
func receive(_ data:Data,_ v:Receipt)->String {
    guard !prefs.bool(forKey:"pauseInbox") else{return "PAUSED"}
    guard data.count <= 32768,let req = try? JSONDecoder().decode(Incoming.self,from:data),
          let rows = req.validated() else{return "INVALID"}
    guard v.editing != nil || (!v.busy && !v.moving && !v.scaling && !v.transitioning && v.motion == nil && v.drag == nil) else{return "BUSY"}
    let db = v.db
    guard db.writable else{return "ERROR"}
    db.rollover()
    guard db.record.date == day() else{return "ERROR"}
    if db.record.items.contains(where:{$0.sourceKey == rows[0].sourceKey}) {return "DUPLICATE"}
    let old = db.record,history = db.history,redo = db.redoHistory
    db.change(old.active+rows)
    guard db.warning.isEmpty else {db.record = old;db.history = history;db.redoHistory = redo;return "ERROR"}
    if let index = v.editing {
        // Append only. Resizing or rebuilding the controls would move the field editor.
        let adding = index == v.shown.count
        let incoming = db.record.active.suffix(rows.count)
        v.shown.append(contentsOf:incoming)
        v.heights.append(contentsOf:incoming.map(v.rowHeight))
        if adding {v.editing = v.shown.count}
        v.pendingImportLayout = true
        v.matchDraft(v.name.stringValue)
    } else {
        v.refresh()
        if !v.folded {v.offset = max(0,v.total-v.viewport.height)}
        v.updateTips()
    }
    v.notifyAdded(rows)
    return "ADDED "+String(rows.count)
}
func listen(_ v:Receipt) {
    target = v
    receiver = CFMessagePortCreateLocal(nil,inboxName,{_,_,bytes,_ in
        guard let bytes,let v = target else{return nil}
        return Unmanaged.passRetained(Data(receive(bytes as Data,v).utf8) as CFData)
    },nil,nil)
    if let p = receiver {CFMessagePortSetDispatchQueue(p,.main)}
    else {v.db.warning = "本地接收入口不可用";v.needsDisplay = true}
}
func submit()->Never {
    let data = FileHandle.standardInput.readData(ofLength:32769)
    guard data.count<=32768,let req = try? JSONDecoder().decode(Incoming.self,from:data),req.validated() != nil else {print("INVALID");exit(1)}
    guard let p = CFMessagePortCreateRemote(nil,inboxName) else {print("OFFLINE");exit(2)}
    var response:Unmanaged<CFData>?
    let code = CFMessagePortSendRequest(p,1,data as CFData,2,4,CFRunLoopMode.defaultMode.rawValue,&response)
    guard code == 0,let reply = response?.takeRetainedValue() else {print("UNCONFIRMED");exit(3)}
    let result = String(decoding:reply as Data,as:UTF8.self)
    print(result);exit(result.hasPrefix("ADDED ") || result == "DUPLICATE" ? 0:1)
}
