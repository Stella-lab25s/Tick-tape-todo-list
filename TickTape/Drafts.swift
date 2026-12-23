import AppKit

private struct SavedDraft:Codable {
    let id:UUID?
    let text:String
    let time:String
    let active:Bool
    let inTime:Bool
}

extension Receipt {
    private var draftFile:URL {db.folder.appendingPathComponent("drafts.json")}

    func scheduleDraft(){
        draftTimer?.invalidate()
        draftTimer = Timer.scheduledTimer(withTimeInterval:0.4,repeats:false){[weak self] _ in
            self?.flushDrafts()
        }
    }

    @discardableResult func flushDrafts()->Bool {
        draftTimer?.invalidate();draftTimer = nil
        var copy = drafts
        var activeID:UUID?
        if let i = editing {
            let original = i < shown.count ? shown[i]:nil
            activeID = original?.id
            let text = name.currentEditor()?.string ?? name.stringValue
            let clock = time.currentEditor()?.string ?? time.stringValue
            if text == (original?.text ?? "") && clock == (original?.time ?? "") {
                copy.removeValue(forKey:activeID)
            } else {
                copy[activeID] = (text,clock)
            }
        }
        let saved = copy.map { id,d in
            SavedDraft(id:id,text:d.text,time:d.time,active:editing != nil && activeID == id,inTime:time.currentEditor() != nil)
        }
        do {
            if saved.isEmpty {
                if fm.fileExists(atPath:draftFile.path) {try fm.removeItem(at:draftFile)}
            } else {
                try JSONEncoder().encode(saved).write(to:draftFile,options:.atomic)
            }
            if !draftWarning.isEmpty {draftWarning = "";needsDisplay = true}
            return true
        } catch {
            draftWarning = "草稿未保存，请检查磁盘";needsDisplay = true
            return false
        }
    }

    func restoreDrafts(){
        guard fm.fileExists(atPath:draftFile.path) else{return}
        do {
            let saved = try JSONDecoder().decode([SavedDraft].self,from:Data(contentsOf:draftFile))
            for d in saved where d.id == nil || shown.contains(where:{$0.id == d.id}) {
                drafts[d.id] = (d.text,d.time)
            }
            needsDisplay = true
            if let d = saved.first(where:{$0.active}),drafts[d.id] != nil {
                if folded {folded = false;resize()}
                edit(shown.firstIndex(where:{$0.id == d.id}) ?? shown.count,d.inTime)
            }
        } catch {
            draftWarning = "草稿读取失败，已保留备份"
            do {try fm.moveItem(at:draftFile,to:db.folder.appendingPathComponent("drafts-\(UUID()).backup"))}
            catch {draftWarning = "草稿读取失败，请检查磁盘"}
            needsDisplay = true
        }
    }
}
