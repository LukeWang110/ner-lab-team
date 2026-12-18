import Foundation
import NaturalLanguage

struct Entity: Codable {
    let label: String
    let text: String
    let start: Int
    let end: Int
    let confidence: Double?
}
struct Output: Codable {
    let model: String
    let elapsed_ms: Double
    let entities: [Entity]
}
func apple(_ text: String) -> Output {
    let clock = Date()
    let tagger = NLTagger(tagSchemes: [.nameType])
    tagger.string = text
    let labels: [NLTag: String] = [.personalName:"person", .organizationName:"organization", .placeName:"location"]
    var rows = [Entity]()
    tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                         options: [.joinNames, .omitWhitespace, .omitPunctuation]) { tag,r in
        if let tag, let label=labels[tag] {
            let start = text[..<r.lowerBound].unicodeScalars.count
            let piece = String(text[r])
            rows.append(Entity(label:label,text:piece,start:start,end:start+piece.unicodeScalars.count,confidence:nil))
        }
        return true
    }
    return Output(model:"Apple NLTagger", elapsed_ms: -clock.timeIntervalSinceNow * 1000, entities:rows)
}

let base = Bundle.main.bundleURL.deletingLastPathComponent()
func path(_ p:String) -> URL { base.appendingPathComponent(p) }
let pythonPath = ".local-ner/runtime/bin/python"
func installed() -> Bool {
    FileManager.default.fileExists(atPath:path(".local-ner/verified").path) &&
    FileManager.default.isExecutableFile(atPath:path(pythonPath).path)
}
struct Failure: LocalizedError {
    var reason: String
    var errorDescription:String? {reason}
}

// All requests run on the same background queue, keeping the model in memory.
final class Worker {
    var child: Process?
    var input:FileHandle?
    var output:FileHandle?
    func stop() {
        try? input?.close()
        if let p=child, p.isRunning {p.terminate()}
        child=nil
    }
    func predict(_ text:String, _ labels:[String], _ threshold:Double) throws -> Data {
        if child?.isRunning != true {
            let p=Process(), to=Pipe(), from=Pipe()
            p.executableURL=path(pythonPath)
            p.arguments=[path("gliner_local.py").path,"--worker"]
            p.currentDirectoryURL=base
            p.standardInput=to
            p.standardOutput=from
            p.standardError=FileHandle.nullDevice
            try p.run()
            child=p
            input=to.fileHandleForWriting
            output=from.fileHandleForReading
        }
        var request=try JSONSerialization.data(withJSONObject:["text":text,"labels":labels,"threshold":threshold])
        request.append(10)
        try input?.write(contentsOf:request)
        var result=Data()
        while result.last != 10 {
            guard let chunk=output?.availableData, !chunk.isEmpty else {
                stop()
                throw Failure(reason:"GLiNER could not load. Run Install-GLiNER.command to check the installation.")
            }
            result.append(chunk)
        }
        if let obj=try JSONSerialization.jsonObject(with:result) as? [String:Any], let message=obj["error"] as? String {
            throw Failure(reason:message)
        }
        return result
    }
}
