import SwiftUI
import UIKit

struct Quest: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var title: String
    var group: String
    var points: Int
    var photo: Bool
}
struct Entry: Codable, Identifiable {
    var id = UUID().uuidString
    var quest: String
    var title: String
    var date: Date
    var photo: String?
    var points: Int
}
struct Day: Codable {
    var entries: [Entry] = []
    var planned: [Quest] = []
    var rest = false
    var settled = false
    var bonuses: Set<String> = []
}
struct Purchase: Codable, Identifiable {
    var id = UUID().uuidString
    var item: String
    var room: Int
    var paid: Int
}
struct Item: Identifiable {
    var id: String { name }
    var name: String
    var icon: String
    var price: Int
    var book = false
}
let rooms = ["The Library","Writing Study","Bedchamber","Tea Room","Dining Room","Conservatory","Music Room","Art Gallery","Archives","Drawing Room","Dressing Room","Grand Ballroom"]
let catalog: [Item] = [
    .init(name:"Walnut bookcase",icon:"books.vertical.fill",price:400),
    .init(name:"Velvet armchair",icon:"chair.lounge.fill",price:250),
    .init(name:"Reading lamp",icon:"lamp.floor.fill",price:100),
    .init(name:"Mahogany desk",icon:"deskview",price:500),
    .init(name:"Vintage sofa",icon:"sofa.fill",price:350),
    .init(name:"Framed landscape",icon:"photo.artframe",price:120),
    .init(name:"Grand piano",icon:"pianokeys",price:900),
    .init(name:"Porcelain tea service",icon:"cup.and.saucer.fill",price:150),
    .init(name:"Grand chandelier",icon:"chandelier.fill",price:650),
    .init(name:"Writing cabinet",icon:"cabinet.fill",price:220),
    .init(name:"The Gilded Archive",icon:"book.closed.fill",price:50,book:true),
    .init(name:"Letters from the North",icon:"book.closed.fill",price:75,book:true),
    .init(name:"A Map of Quiet Places",icon:"book.closed.fill",price:90,book:true),
    .init(name:"The Hour of Golden Ink",icon:"book.closed.fill",price:125,book:true),
    .init(name:"The Last Garden",icon:"book.closed.fill",price:150,book:true),
    .init(name:"An Atlas of Lost Libraries",icon:"book.closed.fill",price:200,book:true),
    .init(name:"A Winter of Letters",icon:"book.closed.fill",price:260,book:true),
    .init(name:"The Estate Chronicle",icon:"book.closed.fill",price:400,book:true)
]
let defaultQuests: [Quest] = [
    .init(title:"Make the bed",group:"Morning",points:10,photo:true),
    .init(title:"Prepare tea",group:"Morning",points:5,photo:true),
    .init(title:"Shower and get dressed",group:"Morning",points:15,photo:false),
    .init(title:"Brush teeth",group:"Morning",points:10,photo:false),
    .init(title:"Write 500 words",group:"Daytime",points:30,photo:false),
    .init(title:"Put clothes away",group:"Evening",points:10,photo:true),
    .init(title:"Reset the room",group:"Evening",points:20,photo:true),
    .init(title:"Brush teeth before bed",group:"Evening",points:10,photo:false)
]
struct Ledger: Codable {
    var quills = 0
    var quests = defaultQuests
    var days: [String:Day] = [:]
    var purchases: [Purchase] = []
    var lastDay: String?
    var seed = UInt64.random(in: 1...UInt64.max)
}
@MainActor final class Estate: ObservableObject {
    @Published var ledger = Ledger()
    @Published var today = ""
    @Published var message = ""
    let calendar = Calendar.current
    let start = "2027-01-01"
    let folder: URL
    init() {
        folder = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("LiteraryEstate",isDirectory:true)
        try? FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        if let data = try? Data(contentsOf:folder.appendingPathComponent("ledger.json")), let result = try? JSONDecoder().decode(Ledger.self,from:data) { ledger=result }
        refresh()
    }
    func key(_ date: Date) -> String {
        let f = DateFormatter(); f.locale=Locale(identifier:"en_US_POSIX"); f.calendar=Calendar(identifier:.gregorian); f.dateFormat="yyyy-MM-dd"; return f.string(from:date)
    }
    func date(_ key: String) -> Date? {
        let f=DateFormatter(); f.locale=Locale(identifier:"en_US_POSIX"); f.calendar=Calendar(identifier:.gregorian); f.dateFormat="yyyy-MM-dd"; return f.date(from:key)
    }
    func save() {
        do { let data=try JSONEncoder().encode(ledger); try data.write(to:folder.appendingPathComponent("ledger.json"),options:.atomic) }
        catch { message="Could not save progress: "+error.localizedDescription }
    }
    var day: Day { ledger.days[today] ?? Day(planned:ledger.quests) }
    var sale: Bool {
        var h=ledger.seed
        for b in today.utf8 { h=(h ^ UInt64(b)) &* 1099511628211 }
        return h % 11 == 0
    }
    var unlocked: Int {
        let now=Date(), year=calendar.component(.year,from:now)
        return year<2027 ? 1 : (year>2027 ? 12 : max(1,calendar.component(.month,from:now)))
    }
    func refresh() {
        let current=key(Date()); today=current
        if let previous=ledger.lastDay, previous<current, let first=date(previous) {
            var cursor=first
            while key(cursor)<current {
                let k=key(cursor)
                var d=ledger.days[k] ?? Day(planned:ledger.quests)
                if !d.settled {
                    if k>=start && !d.rest && !d.planned.isEmpty {
                        let count=d.planned.filter{ q in d.entries.contains{$0.quest==q.id} }.count
                        let missed=d.planned.count-count
                        let penalty=min(30,missed*5+(count*2<d.planned.count ? 20 : 0))
                        ledger.quills=max(0,ledger.quills-penalty)
                    }
                    d.settled=true; ledger.days[k]=d
                }
                guard let next=calendar.date(byAdding:.day,value:1,to:cursor) else { break }
                cursor=next
            }
        }
        if ledger.days[current]==nil { ledger.days[current]=Day(planned:ledger.quests) }
        if ledger.lastDay==nil || ledger.lastDay!<current { ledger.lastDay=current }
        save()
    }
    func complete(_ q: Quest, image: UIImage?=nil) {
        refresh()
        var d=day
        guard !d.settled, !d.entries.contains(where:{$0.quest==q.id}), !q.photo || image != nil else {return}
        let now=Date()
        var filename: String?
        if let image=image {
            let name=UUID().uuidString+".jpg"
            guard let data=image.jpegData(compressionQuality:0.65) else {message="Photo could not be saved."; return}
            do {try data.write(to:folder.appendingPathComponent(name),options:.atomic); filename=name}
            catch {message="Photo could not be saved.";return}
        }
        d.entries.append(Entry(quest:q.id,title:q.title,date:now,photo:filename,points:q.points))
        ledger.quills+=q.points
        for group in ["Morning","Evening"] {
            let qs=d.planned.filter{$0.group==group}
            if !qs.isEmpty && qs.allSatisfy({ q in d.entries.contains{$0.quest==q.id}}) && !d.bonuses.contains(group) {
                d.bonuses.insert(group);ledger.quills+=20
            }
        }
        if !d.planned.isEmpty && d.planned.allSatisfy({q in d.entries.contains{$0.quest==q.id}}) && !d.bonuses.contains("All") {
            d.bonuses.insert("All");ledger.quills+=50
        }
        ledger.days[today]=d;save()
    }
    func price(_ item: Item) -> Int { sale ? (item.price+1)/2 : item.price }
    func buy(_ item: Item, room: Int) {
        refresh(); guard room<unlocked, ledger.quills>=price(item), !owns(item,room:room) else {return}
        let p=price(item);ledger.quills-=p;ledger.purchases.append(Purchase(item:item.name,room:room,paid:p));save()
    }
    func owns(_ item: Item,room:Int)->Bool { ledger.purchases.contains{$0.item==item.name && (item.book || $0.room==room)} }
    func restToggle() { refresh(); var d=day;guard !d.settled else{return};d.rest.toggle();ledger.days[today]=d;save() }
    func add(_ q: Quest) { ledger.quests.append(q);var d=day;d.planned.append(q);ledger.days[today]=d;save() }
    func remove(_ q: Quest) { ledger.quests.removeAll{$0.id==q.id};var d=day;d.planned.removeAll{$0.id==q.id};ledger.days[today]=d;save() }
}
struct Camera: UIViewControllerRepresentable {
    var completion:(UIImage?)->Void
    func makeCoordinator()->Coordinator {Coordinator(completion)}
    func makeUIViewController(context:Context)->UIImagePickerController {
        let p=UIImagePickerController();p.sourceType = .camera;p.delegate=context.coordinator;p.cameraCaptureMode = .photo;return p
    }
    func updateUIViewController(_ uiViewController:UIImagePickerController,context:Context){}
    final class Coordinator:NSObject,UIImagePickerControllerDelegate,UINavigationControllerDelegate {
        let done:(UIImage?)->Void
        init(_ done:@escaping(UIImage?)->Void){self.done=done}
        func imagePickerControllerDidCancel(_ picker:UIImagePickerController){done(nil)}
        func imagePickerController(_ picker:UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]){done(info[.originalImage] as? UIImage)}
    }
}
let gold=Color(red:0.83,green:0.69,blue:0.43)
let ink=Color(red:0.10,green:0.14,blue:0.13)
let panel=Color(red:0.17,green:0.23,blue:0.21)
struct EstateView: View {
    @StateObject var estate=Estate()
    @Environment(\.scenePhase) var phase
    @State var tab="Quests"
    @State var selectedRoom=0
    @State var cameraQuest:Quest?
    @State var addQuest=false
    @State var title=""
    @State var group="Morning"
    @State var points=10
    @State var proof=false
    @State var showingError=false
    let tabs=["Quests","Mansion","Catalogue","Journal","Routines"]
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:21) {
                Image(systemName:"building.columns.fill").font(.system(size:40)).foregroundStyle(gold)
                Text("The Literary\nEstate").font(.system(size:29,weight:.semibold,design:.serif))
                Text("THE 2027 CHRONICLE").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(gold)
                Divider()
                ForEach(tabs,id:\.self){ t in
                    Button {tab=t} label:{HStack{Image(systemName:icon(t)).frame(width:26);Text(t);Spacer()}.padding(12).background(tab==t ? gold.opacity(0.18):Color.clear,in:RoundedRectangle(cornerRadius:9))}
                    .buttonStyle(.plain).foregroundStyle(tab==t ? gold:Color.white.opacity(0.8))
                }
                Spacer()
                Label("\(estate.ledger.quills) Quills",systemImage:"feather").font(.title3.bold()).foregroundStyle(gold)
                Text("Private · on this iPad").font(.caption).foregroundStyle(.secondary)
            }.padding(24).frame(width:235).background(panel)
            ScrollView {
                VStack(alignment:.leading,spacing:22) {
                    HStack {Text(tab).font(.system(size:40,weight:.medium,design:.serif));Spacer();Text(estate.today).foregroundStyle(gold)}
                    if estate.sale {Label("Surprise auction · 50% off today",systemImage:"sparkles").font(.headline).foregroundStyle(gold).padding().frame(maxWidth:.infinity,alignment:.leading).background(panel,in:RoundedRectangle(cornerRadius:12))}
                    switch tab {
                    case "Mansion": mansion
                    case "Catalogue": shop
                    case "Journal": journal
                    case "Routines": routines
                    default: quests
                    }
                }.padding(30).frame(maxWidth:950)
            }.frame(maxWidth:.infinity).background(ink)
        }.background(ink).foregroundStyle(.white).preferredColorScheme(.dark)
        .onChange(of:phase){_,p in if p == .active {estate.refresh()} }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.significantTimeChangeNotification)){_ in estate.refresh()}
        .fullScreenCover(item:$cameraQuest){q in Camera{img in cameraQuest=nil;if let img=img{estate.complete(q,image:img)}}.ignoresSafeArea()}
        .alert("Notice",isPresented:$showingError){Button("OK",role:.cancel){}} message:{Text(estate.message)}
        .onChange(of:estate.message){_,m in if !m.isEmpty{showingError=true}}
        .sheet(isPresented:$addQuest){newQuest}
    }
    func icon(_ t:String)->String {["Quests":"checkmark.seal","Mansion":"building.columns","Catalogue":"bag","Journal":"book.closed","Routines":"list.bullet.rectangle"][t] ?? "circle"}
    func card<Content:View>(@ViewBuilder _ content:()->Content)->some View {content().padding(18).frame(maxWidth:.infinity,alignment:.leading).background(panel,in:RoundedRectangle(cornerRadius:14))}
    var quests:some View {
        VStack(alignment:.leading,spacing:16){
            card {
                let d=estate.day
                Text("\(d.entries.count) / \(d.planned.count) quests completed").font(.title2.bold())
                ProgressView(value:Double(d.entries.count),total:Double(max(1,d.planned.count))).tint(gold)
                Toggle("Planned rest / illness day (no penalties)",isOn:Binding(get:{estate.day.rest},set:{_ in estate.restToggle()})).tint(gold)
            }
            ForEach(["Morning","Daytime","Evening"],id:\.self){g in
                Text(g).font(.title2.bold()).foregroundStyle(gold)
                ForEach(estate.day.planned.filter{$0.group==g}){q in
                    let done=estate.day.entries.contains{$0.quest==q.id}
                    card{HStack {
                        Image(systemName:done ? "checkmark.circle.fill":q.photo ? "camera.fill":"circle").font(.title2).foregroundStyle(done ? .green:gold)
                        VStack(alignment:.leading){Text(q.title).font(.headline);Text(q.photo ? "Camera proof required":"Self-confirmation").font(.caption).foregroundStyle(.secondary)}
                        Spacer();Text("+\(q.points)").foregroundStyle(gold)
                        Button(done ? "Done":q.photo ? "Capture":"Complete"){
                            if q.photo {if UIImagePickerController.isSourceTypeAvailable(.camera){cameraQuest=q}else{estate.message="Camera unavailable on this device."}}
                            else {estate.complete(q)}
                        }.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink).disabled(done)
                    }}
                }
            }
            Text("Uncompleted quests incur 5 Quills each, plus 20 if fewer than half are completed. The daily deduction is capped at 30. Rest days are exempt. The penalty starts January 1, 2027, and is settled when you reopen the app.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    var mansion:some View {
        VStack(alignment:.leading,spacing:16){
            LazyVGrid(columns:[GridItem(.adaptive(minimum:180))],spacing:12){
                ForEach(rooms.indices,id:\.self){i in
                    Button{selectedRoom=i}label:{
                        VStack(alignment:.leading,spacing:8){
                            Image(systemName:i<estate.unlocked ? "door.left.hand.open":"lock.fill").font(.system(size:42)).foregroundStyle(gold)
                            Text(rooms[i]).font(.headline)
                            Text(Calendar.current.monthSymbols[i]).font(.caption).foregroundStyle(.secondary)
                        }.padding(16).frame(maxWidth:.infinity,alignment:.leading).background(panel,in:RoundedRectangle(cornerRadius:12)).overlay(RoundedRectangle(cornerRadius:12).stroke(selectedRoom==i ? gold:Color.clear))
                    }.buttonStyle(.plain).disabled(i>=estate.unlocked)
                }
            }
            Text(rooms[selectedRoom]).font(.title2.bold())
            let owned=estate.ledger.purchases.filter{$0.room==selectedRoom}
            card{
                if owned.isEmpty {Text("An empty room awaits your collection.").foregroundStyle(.secondary)}
                else {LazyVGrid(columns:[GridItem(.adaptive(minimum:120))],spacing:15){ForEach(owned){p in
                    VStack{Image(systemName:catalog.first{$0.name==p.item}?.icon ?? "book").font(.system(size:38)).foregroundStyle(gold);Text(p.item).font(.caption).multilineTextAlignment(.center)}.frame(height:90).frame(maxWidth:.infinity)
                }}}
                Button("Furnish this room"){tab="Catalogue"}.buttonStyle(.bordered).tint(gold)
            }
        }
    }
    var shop:some View {
        VStack(alignment:.leading,spacing:16){
            Picker("Furnish room",selection:$selectedRoom){ForEach(0..<estate.unlocked,id:\.self){Text(rooms[$0]).tag($0)}}.pickerStyle(.menu).tint(gold)
            LazyVGrid(columns:[GridItem(.adaptive(minimum:185))],spacing:12){
                ForEach(catalog){item in
                    card{VStack(alignment:.leading,spacing:12){
                        Image(systemName:item.icon).font(.system(size:42)).foregroundStyle(gold).frame(height:57)
                        Text(item.name).font(.headline)
                        if estate.sale{Text("\(item.price) Quills").strikethrough().foregroundStyle(.secondary).font(.caption)}
                        Text("\(estate.price(item)) Quills").foregroundStyle(gold)
                        Button(estate.owns(item,room:selectedRoom) ? "Owned":"Purchase"){estate.buy(item,room:selectedRoom)}.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink).disabled(estate.owns(item,room:selectedRoom)||estate.ledger.quills<estate.price(item))
                    }}
                }
            }
        }
    }
    var journal:some View {
        VStack(alignment:.leading,spacing:14){
            ForEach(estate.ledger.days.keys.sorted(by:>),id:\.self){k in
                if let d=estate.ledger.days[k], !d.entries.isEmpty {
                    Text(k).font(.title2.bold()).foregroundStyle(gold)
                    ForEach(d.entries){e in card{HStack{
                        if let f=e.photo,let img=UIImage(contentsOfFile:estate.folder.appendingPathComponent(f).path){Image(uiImage:img).resizable().scaledToFill().frame(width:100,height:80).clipped().clipShape(RoundedRectangle(cornerRadius:7))}
                        VStack(alignment:.leading){Text(e.title).font(.headline);Text(e.date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)}
                        Spacer();Text("+\(e.points)").foregroundStyle(gold)
                    }}}
                }
            }
            if estate.ledger.days.values.allSatisfy({$0.entries.isEmpty}){Text("Your completed quests and photographic evidence will appear here.").foregroundStyle(.secondary)}
        }
    }
    var routines:some View {
        VStack(alignment:.leading,spacing:15){
            Button("Add a quest"){title="";addQuest=true}.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink)
            ForEach(estate.ledger.quests){q in card{HStack{
                VStack(alignment:.leading){Text(q.title).font(.headline);Text("\(q.group) · \(q.points) Quills · \(q.photo ? "Photo":"Self-confirmed")").font(.caption).foregroundStyle(.secondary)}
                Spacer();Button(role:.destructive){estate.remove(q)}label:{Image(systemName:"trash")}.buttonStyle(.borderless)
            }}}
        }
    }
    var newQuest:some View {
        NavigationStack {Form{
            TextField("Habit name",text:$title)
            Picker("Routine",selection:$group){ForEach(["Morning","Daytime","Evening"],id:\.self){Text($0)}}
            Stepper("\(points) Quills",value:$points,in:5...50,step:5)
            Toggle("Require camera proof",isOn:$proof)
            Button("Save quest"){estate.add(Quest(title:title.trimmingCharacters(in:.whitespacesAndNewlines),group:group,points:points,photo:proof));addQuest=false}.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
        }.navigationTitle("New Quest").toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){addQuest=false}}}}
    }
}
@main struct LiteraryEstateApp: App {
    var body:some Scene {WindowGroup{EstateView()}}
}
