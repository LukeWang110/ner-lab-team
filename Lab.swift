import SwiftUI
import AppKit
import Darwin

let demo = ["Alice Chen joined Northwind Labs in Seattle.", "张伟在上海加入了星河科技有限公司。", "Mia Zhou 代表 Blue River Bank 在 London 与陈磊会面。", "جدو حمدان أحمد محمد", "يرجى مراجعة الاسم الوارد في المرفق: جدو حمدان أحمد محمد.", "上海团队请李明核对翻译费。 | يرجى مراجعة الاسم الوارد في المرفق: جدو حمدان أحمد محمد. | 서울 담당자 김민수 확인 요청. | Maya Chen at Northwind Labs will review the invoice.", "[TEST] INV#A07-119 // USD 1,280.00 | 上海团队请李明核对翻译费。 | يرجى مراجعة الاسم الوارد في المرفق: جدو حمدان أحمد محمد. | REF=٠٧١٩ ** | 서울 담당자 김민수 확인 요청. | Maya Chen at Northwind Labs will review the invoice. | v2_FINAL.pdf #QA"]
let demoTitles = ["English", "Chinese", "Mixed", "Arabic name", "Arabic sentence", "Four languages", "Four languages + noise"]
let queue = DispatchQueue(label:"local.nerlab.inference")
let worker = Worker()
let accent = Color(red:0.04,green:0.48,blue:0.44)
func categoryColor(_ label:String) -> Color {
    switch label {
    case "person": return .blue
    case "location": return .orange
    case "organization": return accent
    default: return .purple
    }
}

final class Session: ObservableObject {
    @Published var text=demo[0]
    @Published var ready=installed()
    @Published var hf=installed()
    @Published var labels="person, organization, location"
    @Published var threshold=0.5
    @Published var result:Output?
    @Published var json=""
    @Published var busy=false
    @Published var status=""
    @Published var copied=false

    func reset() {result=nil; json=""; copied=false; status=""}
    func run() {
        reset()
        let body=text, useHF=hf, limit=threshold
        let fields=labels.components(separatedBy:CharacterSet(charactersIn:",，")).map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}
        busy=true
        status=useHF ? "Running locally. The first run may take a moment…" : "Extracting entities…"
        queue.async { [self] in
            do {
                let data = try useHF ? worker.predict(body,fields,limit) : JSONEncoder().encode(apple(body))
                let parsed = try JSONDecoder().decode(Output.self,from:data)
                let formatted = try JSONSerialization.data(withJSONObject:JSONSerialization.jsonObject(with:data),options:[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes])
                DispatchQueue.main.async { [self] in
                    result=parsed
                    json=String(decoding:formatted,as:UTF8.self)
                    status=""
                    busy=false
                }
            } catch {
                DispatchQueue.main.async { [self] in status=(error as? Failure)?.reason ?? "The operation failed. Check the model installation and try again.";busy=false}
            }
        }
    }

    func install() {
        reset()
        busy=true
        status="Preparing the Python environment…"
        queue.async { [self] in
            guard FileManager.default.fileExists(atPath:path("Install-GLiNER.command").path) else {
                DispatchQueue.main.async { [self] in
                    busy=false
                    status="Keep all files together. Run Install-GLiNER.command from the extracted folder."
                }
                return
            }
            let p=Process(), pipe=Pipe()
            p.executableURL=URL(fileURLWithPath:"/bin/zsh")
            p.arguments=[path("Install-GLiNER.command").path,"--inside"]
            p.currentDirectoryURL=base
            p.standardOutput=pipe
            p.standardError=pipe
            do {
                try p.run()
                while true {
                    let bytes=pipe.fileHandleForReading.availableData
                    if bytes.isEmpty {break}
                    for line in String(decoding:bytes,as:UTF8.self).components(separatedBy:.newlines) where line.hasPrefix("1/4") || line.hasPrefix("2/4") || line.hasPrefix("3/4") || line.hasPrefix("4/4") {
                        DispatchQueue.main.async { [self] in status=line}
                    }
                }
                p.waitUntilExit()
                let success = p.terminationStatus==0 && installed()
                DispatchQueue.main.async { [self] in
                    ready=success
                    busy=false
                    status=success ? "GLiNER is ready to use." : "Installation failed. Check your connection or run Install-GLiNER.command in the extracted folder."
                }
            } catch {
                DispatchQueue.main.async { [self] in status=(error as? Failure)?.reason ?? "The operation failed. Check the model installation and try again.";busy=false}
            }
        }
    }

}

struct Lab: View {
    @StateObject private var model=Session()
    var controls: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Image(systemName:"text.viewfinder").font(.title).foregroundStyle(accent)
                Text("NER Lab Team").font(.title2.bold())
                Spacer()
                Picker("Model",selection:$model.hf) {
                    Text("Apple NLTagger").tag(false)
                    Text("GLiNER2.5 Multi").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:320)
            }
            if model.hf && !model.ready {
                HStack {
                    Text("Download the model (1.17 GB) and dependencies once to run offline.").font(.callout)
                    Spacer()
                    Button("Install GLiNER",action:model.install).buttonStyle(.borderedProminent).tint(accent)
                }.padding(12).background(accent.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
            } else if model.hf {
                HStack {
                    Text("Entity types")
                    TextField("Separate labels with commas",text:$model.labels).textFieldStyle(.roundedBorder)
                    Text("Threshold " + String(format:"%.2f",model.threshold)).monospacedDigit()
                    Slider(value:$model.threshold,in:0.05...0.95,step:0.05).frame(width:110).accessibilityLabel("Confidence threshold")
                }
            } else {
                Text("On-device model  ·  People, organizations, and locations").foregroundStyle(.secondary)
            }
            HStack {
                Text("Input text").font(.headline)
                Spacer()
                Menu("Load Sample") {
                    ForEach(0..<demo.count,id:\.self) { i in
                        Button(demoTitles[i]) {model.text=demo[i];model.reset()}
                    }
                }.fixedSize()
                Button("Clear"){model.text="";model.reset()}
            }
            TextEditor(text:$model.text).accessibilityLabel("Input text").font(.system(size:16)).scrollContentBackground(.hidden)
                .padding(10).frame(height:125)
                .background(Color(nsColor:.textBackgroundColor),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(.quaternary))
            HStack {
                Text(String(model.text.unicodeScalars.count)+" / 240").monospacedDigit().foregroundStyle(.secondary)
                if model.busy {ProgressView().controlSize(.small)}
                Text(model.status).font(.callout).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button("Extract Entities  ⌘↵",action:model.run)
                    .keyboardShortcut(.return,modifiers:.command)
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(accent)
                    .disabled(model.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || model.text.unicodeScalars.count>240 || (model.hf && !model.ready))
            }
        }.disabled(model.busy)
        .onChange(of:model.text) {_,_ in model.reset()}
        .onChange(of:model.hf) {_,useHF in model.ready=installed();model.reset();if !useHF {queue.async {worker.stop()}}}
        .onChange(of:model.labels) {_,_ in model.reset()}
        .onChange(of:model.threshold) {_,_ in model.reset()}
    }

    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            controls
            Divider()
            HStack {
                Text("Results").font(.headline)
                if let r=model.result {
                    Text((r.entities.count == 1 ? "1 entity" : "\(r.entities.count) entities") + String(format:"  ·  %.1f ms",r.elapsed_ms)).foregroundStyle(.secondary)
                    Spacer()
                    Button(model.copied ? "Copied" : "Copy JSON") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(model.json,forType:.string)
                        model.copied=true
                    }
                }
            }
            if let r=model.result, model.text.contains("جدو حمدان أحمد محمد") {
                let hit=r.entities.contains {$0.label == "person" && $0.text == "جدو حمدان أحمد محمد"}
                Text(hit ? "Target name extracted as one person." : "Target name missing or split. Check the entity boundaries.")
                    .font(.callout).foregroundStyle(hit ? Color.primary : Color.orange)
            }
            if let r=model.result, !r.entities.isEmpty {
                ScrollView {
                    VStack(spacing:0) {
                        ForEach(0..<r.entities.count,id:\.self) { i in
                            let e=r.entities[i]
                            HStack(spacing:12) {
                                Text(e.label).font(.callout.weight(.medium)).foregroundStyle(categoryColor(e.label)).padding(.horizontal,9).padding(.vertical,4).background(categoryColor(e.label).opacity(0.1),in:Capsule()).frame(width:138,alignment:.leading)
                                Text(e.text).font(.body.weight(.medium)).textSelection(.enabled)
                                Spacer()
                                Text("[\(e.start), \(e.end))").monospacedDigit().foregroundStyle(.secondary)
                                if let score=e.confidence {Text(String(format:"%.3f",score)).monospacedDigit().frame(width:64)}
                            }.padding(.vertical,8)
                            Divider()
                        }
                    }
                }
            } else {
                Text(model.result==nil ? "Choose a sample or paste text, then press ⌘↵ to extract entities." : "No entities found.").foregroundStyle(.secondary).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            Text("Offsets start at 0 and exclude the end position. "+(model.hf ? "Scores show model confidence." : "Apple NLTagger shows no scores here.")+"  Input is not logged.").font(.caption).foregroundStyle(.secondary)
        }.padding(24).frame(minWidth:730,minHeight:610)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) {_ in if !model.busy {model.ready=installed()}}
    }
}

@main
struct NERLab: App {
    init() {
        if CommandLine.arguments.contains("--apple") {
            let raw=FileHandle.standardInput.readDataToEndOfFile()
            let output=apple(String(decoding:raw,as:UTF8.self))
            let data=try! JSONEncoder().encode(output)
            print(String(decoding:data,as:UTF8.self))
            exit(0)
        }
        signal(SIGPIPE,SIG_IGN)
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps:true)
    }
    var body:some Scene {
        Window("NER Lab Team",id:"main") {Lab()}
            .defaultSize(width:810,height:680)
            .windowResizability(.contentMinSize)
    }
}
