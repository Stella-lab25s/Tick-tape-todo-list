import Foundation
let prefs = CommandLine.arguments.contains("--preview") ? UserDefaults(suiteName:"studio.ticktape.preview")! : UserDefaults.standard
let fm = FileManager.default
func day(_ date: Date = Date()) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier:"en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from:date)
}
func clockText(_ raw:String) -> String? {
    var s = raw.folding(options:.widthInsensitive,locale:nil).trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"：",with:":")
    if s.isEmpty { return "" }
    guard s.allSatisfy({$0 == ":" || ("0"..."9").contains($0)}) else{return nil}
    if !s.contains(":"),s.count == 3 || s.count == 4 {s.insert(":",at:s.index(s.endIndex,offsetBy:-2))}
    let a = s.split(separator:":",omittingEmptySubsequences:false)
    guard a.count == 2,a.allSatisfy({(1...2).contains($0.count)}), let h = Int(a[0]), let m = Int(a[1]), (0..<24).contains(h), (0..<60).contains(m) else {return nil}
    return String(format:"%02d:%02d",h,m)
}
struct TaskRow: Codable, Equatable {
    var id = UUID()
    var text:String
    var time = ""
    var done = false
    var rank = 0.0
    var removed = false
    var stamp = Date()
    var sourceKey:String?
}
struct Record: Codable {
    var date = day()
    var items = [TaskRow]()
    var active:[TaskRow] { items.filter{!$0.removed}.sorted{$0.rank < $1.rank} }
    mutating func merge(_ other:Record) {
        for t in other.items {
            if let i = items.firstIndex(where:{$0.id == t.id}) {
                if items[i].stamp < t.stamp {items[i] = t}
            } else {items.append(t)}
        }
    }
    mutating func roll(_ today:String) {
        guard date < today else {return}
        for i in items.indices where items[i].done { items[i].removed = true;items[i].text = "";items[i].time = "" }
        date = today
    }
}
final class Store {
    let folder:URL
    var file:URL {folder.appendingPathComponent("today.json")}
    var record = Record()
    var history = [[TaskRow]]()
    var redoHistory = [[TaskRow]]()
    // Transfer a snapshot between stacks so the shared 30-step cap stays intact.
    func historyTarget(redo:Bool)->[TaskRow]? {
        if redo {
            guard let rows = redoHistory.popLast() else{return nil}
            history.append(record.active)
            return rows
        }
        guard let rows = history.popLast() else{return nil}
        redoHistory.append(record.active)
        return rows
    }
    var warning = ""
    var writable = true
    var syncRoot:URL?
    var cloud:URL? {
        if let test = syncRoot {return test}
        guard let p = prefs.string(forKey:"cloud") else{return nil}
        return URL(fileURLWithPath:p).appendingPathComponent("TickTape-Sync")
    }
    init(_ root:URL) {
        folder = root
        do {
            try fm.createDirectory(at:root,withIntermediateDirectories:true)
            if fm.fileExists(atPath:file.path) {record = try read(file)}
            rollover()
        } catch {writable = false; warning = "本地数据读取失败，已保护原文件"}
    }
    func read(_ url:URL) throws -> Record { try JSONDecoder().decode(Record.self,from:Data(contentsOf:url)) }
    func write(_ data:Record,_ url:URL) throws {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        let bytes = try e.encode(data)
        if (try? Data(contentsOf:url)) != bytes {try bytes.write(to:url,options:.atomic)}
    }
    func rollover() {
        guard record.date < day(),writable else{return}
        do {
            try write(record,folder.appendingPathComponent(record.date+".json"))
            record.roll(day()); history.removeAll();redoHistory.removeAll();save()
        } catch {warning = "归档失败，请检查磁盘"}
    }
    func change(_ rows:[TaskRow], undo:Bool = false) {
        let old = record.active
        guard old != rows else{return}
        if !undo {redoHistory.removeAll();history = Array((history+[old]).suffix(30))}
        let now = Date()
        for i in record.items.indices where !record.items[i].removed && !rows.contains(where:{$0.id == record.items[i].id}) {
            record.items[i].removed = true; record.items[i].text = "";record.items[i].time = "";record.items[i].stamp = now
        }
        for (j,var r) in rows.enumerated() {
            r.rank = Double(j)
            if let i = record.items.firstIndex(where:{$0.id == r.id}) {
                if record.items[i] != r {r.stamp = now; record.items[i] = r}
            } else {r.stamp = now;record.items.append(r)}
        }
        save()
    }
    func save() {
        guard writable else{return}
        do {try write(record,file);warning = ""} catch {warning = "未能写入本机，请检查磁盘"}
    }
    func sync() {
        guard let dir = cloud,writable else{return}
        do {
            guard fm.fileExists(atPath:dir.deletingLastPathComponent().path) else {throw CocoaError(.fileNoSuchFile)}
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            let key = syncRoot == nil ? (prefs.string(forKey:"device") ?? UUID().uuidString):folder.lastPathComponent
            if syncRoot == nil {prefs.set(key,forKey:"device")}
            let before = record.active
            for url in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) where url.lastPathComponent.hasPrefix("tasks-") && url.pathExtension == "json" {
                var r = try read(url)
                guard r.date <= day() else {continue}
                r.roll(day()); record.merge(r)
            }
            if before != record.active {history.removeAll();redoHistory.removeAll()}
            save()
            try write(record,dir.appendingPathComponent("tasks-"+key+".json"))
        } catch {warning = "同步未完成，保留本地数据"}
    }
}
