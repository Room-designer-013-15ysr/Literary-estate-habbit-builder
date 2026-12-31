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

/// A live, original illustrated room. Purchased items are drawn at stable positions,
/// so rooms are always immediately recognizable and furnishings never disappear on relaunch.
struct EstateRoomScene: View {
    let index: Int
    let purchases: [Purchase]
    var items: Set<String> { Set(purchases.map(\.item)) }
    var bookCount: Int { purchases.filter { p in catalog.contains { $0.name == p.item && $0.book } }.count }
    let palettes: [[UInt32]] = [
        [0x354742,0x203430,0x8d6140],[0x474454,0x292638,0x775538],
        [0x6a5758,0x38292d,0x7d5740],[0x716d52,0x514c32,0x98734e],
        [0x63403a,0x361e20,0x775134],[0x456955,0x273e33,0x9a7857],
        [0x405465,0x253641,0x855d43],[0x655849,0x3b3125,0x906742],
        [0x48564b,0x25372f,0x7d5638],[0x6b5345,0x3e2d25,0x936747],
        [0x5a5968,0x34313f,0x956844],[0x5c4d64,0x302439,0xa0774b]
    ]
    func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255)/255, green: Double((hex >> 8) & 255)/255, blue: Double(hex & 255)/255)
    }
    func rect(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ fill: UInt32,_ r: CGFloat = 0) {
        let p = Path(roundedRect: CGRect(x:x,y:y,width:w,height:h),cornerRadius:r)
        c.fill(p,with:.color(color(fill)))
    }
    func outline(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ stroke: UInt32,_ width: CGFloat = 1) {
        c.stroke(Path(CGRect(x:x,y:y,width:w,height:h)),with:.color(color(stroke)),lineWidth:width)
    }
    func poly(_ c: GraphicsContext,_ points: [CGPoint],_ fill: UInt32) {
        guard let first=points.first else{return}
        var p=Path();p.move(to:first)
        for pt in points.dropFirst(){p.addLine(to:pt)}
        p.closeSubpath();c.fill(p,with:.color(color(fill)))
    }
    func line(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ x2: CGFloat,_ y2: CGFloat,_ stroke: UInt32,_ width: CGFloat = 1) {
        var p=Path();p.move(to:CGPoint(x:x,y:y));p.addLine(to:CGPoint(x:x2,y:y2))
        c.stroke(p,with:.color(color(stroke)),lineWidth:width)
    }
    func oval(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ fill: UInt32) {
        c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)),with:.color(color(fill)))
    }
    func shadow(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ w: CGFloat) {
        c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:w,height:14)),with:.color(.black.opacity(0.27)))
    }
    func books(_ c: GraphicsContext,_ x: CGFloat,_ y: CGFloat,_ count: Int) {
        let shades:[UInt32]=[0x963f45,0x426b55,0x294e72,0x9a733b,0x735275,0x566e71,0x7b3d32,0x344b41]
        for i in 0..<min(count,8) {
            let bx=x+CGFloat(i)*12, h=CGFloat(25+(i%3)*4)
            rect(c,bx,y-h,10,h,shades[i],1)
            rect(c,bx+1,y-h+5,8,1,0xd8b56c)
            rect(c,bx+1,y-6,8,1,0xd8b56c)
        }
    }
    var body: some View {
        Canvas { context,size in
            var c=context
            c.scaleBy(x:size.width/800,y:size.height/480)
            let p=palettes[min(max(index,0),11)]
            // Room shell: plaster, crown molding, paneled wainscoting, oak floor.
            rect(c,0,0,800,480,0x171c1a)
            poly(c,[CGPoint(x:0,y:0),CGPoint(x:68,y:38),CGPoint(x:68,y:310),CGPoint(x:0,y:350)],p[1])
            rect(c,68,38,664,272,p[0])
            poly(c,[CGPoint(x:732,y:38),CGPoint(x:800,y:0),CGPoint(x:800,y:350),CGPoint(x:732,y:310)],p[1])
            poly(c,[CGPoint(x:0,y:350),CGPoint(x:68,y:310),CGPoint(x:732,y:310),CGPoint(x:800,y:350),CGPoint(x:800,y:480),CGPoint(x:0,y:480)],p[2])
            for i in 0..<10 {
                let y=CGFloat(320+i*17)
                line(c,0,y,800,y,0x59402c,1)
            }
            for i in 0..<14 {
                let x=CGFloat(i)*60-25
                line(c,400+(x-400)*0.66,310,x,480,0x61442e,1)
            }
            rect(c,68,39,664,8,0xb69b70)
            rect(c,68,48,664,4,0x4a3929)
            rect(c,68,235,664,75,p[1])
            rect(c,68,232,664,7,0xb49a69)
            for i in 0..<8 {
                let x=CGFloat(80+i*81)
                outline(c,x,246,69,52,0x9c835b,1)
                outline(c,x+4,250,61,44,0x544734,1)
            }
            rect(c,68,305,664,6,0xc0a276)
            // Architectural mullioned window; a fixed feature, not a shop item.
            rect(c,330,64,140,143,0x443321,4)
            rect(c,339,73,122,125,0x788b94,2)
            for i in 0..<3 {
                rect(c,343+CGFloat(i)*40,77,36,117,i==1 ? 0x9baeb3:0x8098a1)
            }
            line(c,400,73,400,198,0x443321,4)
            line(c,339,133,461,133,0x443321,4)
            rect(c,322,204,156,8,0x9b7048,2)
            // Furniture in rear layer.
            if items.contains("Walnut bookcase") {
                shadow(c,85,302,143); rect(c,88,77,135,229,0x4e3122,3)
                rect(c,96,85,119,211,0x241a14)
                for j in 0..<5 {rect(c,96,111+CGFloat(j)*42,119,6,0x8b5c37)}
                rect(c,81,73,149,10,0xa07147,2);rect(c,81,300,149,9,0x80502e,2)
                outline(c,88,83,135,216,0xb78b52,2)
                if bookCount>0 { books(c,102,110,min(bookCount,8)) }
            } else if bookCount>0 {
                // Books remain visible even before buying a bookcase.
                rect(c,105,267,112,9,0x8e603b,2)
                rect(c,114,277,7,29,0x533622);rect(c,200,277,7,29,0x533622)
                books(c,111,266,bookCount)
            }
            if items.contains("Writing cabinet") {
                shadow(c,612,302,105)
                rect(c,615,108,98,195,0x66422b,3);rect(c,612,103,104,9,0xa4774b,2)
                outline(c,624,119,38,111,0xb08754,2);outline(c,666,119,38,111,0xb08754,2)
                oval(c,650,172,5,5,0xd3ad64);oval(c,672,172,5,5,0xd3ad64)
                for j in 0..<2 {outline(c,624,238+CGFloat(j)*26,80,21,0xae8351,1);oval(c,660,246+CGFloat(j)*26,8,3,0xe0ba77)}
            }
            if items.contains("Framed landscape") {
                rect(c,246,96,62,74,0xb89c63,2);outline(c,246,96,62,74,0xf3d99c,1)
                rect(c,252,102,50,62,0x728d9a)
                poly(c,[CGPoint(x:252,y:151),CGPoint(x:269,y:122),CGPoint(x:282,y:138),CGPoint(x:302,y:118),CGPoint(x:302,y:164),CGPoint(x:252,y:164)],0x556c50)
                poly(c,[CGPoint(x:252,y:155),CGPoint(x:280,y:143),CGPoint(x:302,y:154),CGPoint(x:302,y:164),CGPoint(x:252,y:164)],0xa9a16a)
            }
            if items.contains("Grand chandelier") {
                line(c,400,0,400,53,0xd0ac65,3);oval(c,390,48,20,22,0xc19b50)
                for i in 0..<5 {
                    let x=CGFloat(350+i*25)
                    line(c,400,65,x,81,0xc9a557,2)
                    rect(c,x-3,66,6,14,0xe4ce9b,2)
                    oval(c,x-4,58,8,10,0xffd889)
                }
            }
            if items.contains("Grand piano") {
                shadow(c,480,308,130)
                rect(c,494,262,8,50,0x221e1c);rect(c,588,251,8,58,0x221e1c)
                poly(c,[CGPoint(x:478,y:251),CGPoint(x:478,y:224),CGPoint(x:513,y:204),CGPoint(x:588,y:209),CGPoint(x:607,y:235),CGPoint(x:599,y:259),CGPoint(x:492,y:266)],0x242324)
                line(c,483,224,597,224,0xa68a57,2)
                rect(c,483,235,61,18,0xeae1cd,1)
                for i in 0..<12 {line(c,488+CGFloat(i)*5,235,488+CGFloat(i)*5,252,0x5b5147,0.8)}
                for i in 0..<7 {rect(c,490+CGFloat(i)*8,235,3,10,0x222222)}
                rect(c,503,273,37,6,0x412d24,2);rect(c,508,279,5,25,0x412d24);rect(c,530,279,5,25,0x412d24)
            }
            // Front layer: separate stable positions for sofa, desk, chair and lamp.
            if items.contains("Vintage sofa") {
                shadow(c,272,362,220)
                rect(c,287,303,186,45,0x5b3039,9)
                rect(c,296,292,167,42,0x8b4a4d,8)
                rect(c,277,319,206,29,0xa15b5a,6)
                rect(c,273,311,23,47,0x6e363e,7);rect(c,463,311,23,47,0x6e363e,7)
                line(c,339,327,339,346,0x69353c,1);line(c,411,327,411,346,0x69353c,1)
                rect(c,286,350,12,12,0x462b1d);rect(c,460,350,12,12,0x462b1d)
            }
            if items.contains("Mahogany desk") {
                shadow(c,74,443,200)
                rect(c,92,366,174,17,0x4b3022,3)
                rect(c,80,359,194,13,0xa57043,3)
                outline(c,94,361,165,8,0xc49b65,1)
                rect(c,93,383,45,50,0x6a412a,2)
                rect(c,217,383,45,50,0x6a412a,2)
                for i in 0..<3 {
                    let y=387+CGFloat(i)*15
                    outline(c,98,y,35,12,0xae8251,1);outline(c,222,y,35,12,0xae8251,1)
                    oval(c,112,y+4,7,3,0xd6ae69);oval(c,236,y+4,7,3,0xd6ae69)
                }
                rect(c,95,432,8,10,0x442b1c);rect(c,250,432,8,10,0x442b1c)
            }
            if items.contains("Porcelain tea service") {
                let tx:CGFloat=items.contains("Mahogany desk") ? 170:356
                let ty:CGFloat=items.contains("Mahogany desk") ? 358:413
                if !items.contains("Mahogany desk") {
                    oval(c,329,413,102,16,0x976940);rect(c,376,426,8,28,0x654329);oval(c,355,451,50,9,0x654329)
                }
                oval(c,tx-18,ty-3,60,5,0xbfa76a)
                oval(c,tx-12,ty-19,23,20,0xede2cf);oval(c,tx-6,ty-22,11,5,0xe2d6bd)
                line(c,tx+7,ty-12,tx+18,ty-18,0xede2cf,4)
                oval(c,tx+16,ty-8,16,8,0xece2cf)
                rect(c,tx+20,ty-11,8,8,0xf4e9d2,2)
            }
            if items.contains("Velvet armchair") {
                shadow(c,515,432,135)
                rect(c,536,341,96,62,0x31594b,13)
                rect(c,544,348,80,50,0x4a7b62,9)
                rect(c,527,387,113,28,0x619176,9)
                rect(c,519,375,24,45,0x294a3f,8);rect(c,625,375,24,45,0x294a3f,8)
                rect(c,532,418,9,12,0x5c3825);rect(c,626,418,9,12,0x5c3825)
            }
            if items.contains("Reading lamp") {
                shadow(c,676,410,40)
                oval(c,670,404,50,10,0x9d773e)
                rect(c,693,308,4,103,0xd6b36b,1)
                poly(c,[CGPoint(x:679,y:278),CGPoint(x:711,y:278),CGPoint(x:725,y:307),CGPoint(x:665,y:307)],0xdbbd83)
                line(c,665,307,725,307,0xf5dfad,3)
            }
        }
        .aspectRatio(5.0/3.0,contentMode:.fit)
        .clipShape(RoundedRectangle(cornerRadius:13))
        .overlay(RoundedRectangle(cornerRadius:13).stroke(gold.opacity(0.6),lineWidth:1))
        .accessibilityLabel("\(rooms[index]) interior, \(purchases.count) purchased furnishings and books")
    }
}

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
    let tabs=["Quests","Mansion","Map","Catalogue","Journal","Routines"]
    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:21) {
                Image(systemName:"building.columns.fill").font(.system(size:40)).foregroundStyle(gold)
                Text("The Literary\nEstate").font(.system(size:29,weight:.semibold,design:.serif))
                Text("THE 2027 CHRONICLE").font(.caption.weight(.semibold)).tracking(2).foregroundStyle(gold)
                Divider()
                ForEach(tabs,id:\.self){ t in
                    Button {if t=="Catalogue" && selectedRoom>=estate.unlocked {selectedRoom=0};tab=t} label:{HStack{Image(systemName:icon(t)).frame(width:26);Text(t);Spacer()}.padding(12).background(tab==t ? gold.opacity(0.18):Color.clear,in:RoundedRectangle(cornerRadius:9))}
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
                    case "Map": mansionMap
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
    func icon(_ t:String)->String {["Quests":"checkmark.seal","Mansion":"building.columns","Map":"map","Catalogue":"bag","Journal":"book.closed","Routines":"list.bullet.rectangle"][t] ?? "circle"}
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
            HStack {
                Button {tab="Map"} label:{Label("Mansion map",systemImage:"map")}.buttonStyle(.bordered).tint(gold)
                Spacer()
                Button {selectedRoom=max(0,selectedRoom-1)} label:{Image(systemName:"chevron.left")}.disabled(selectedRoom==0)
                Text("\(selectedRoom+1) / 12").font(.subheadline).foregroundStyle(.secondary)
                Button {selectedRoom=min(11,selectedRoom+1)} label:{Image(systemName:"chevron.right")}.disabled(selectedRoom==11)
            }
            HStack(alignment:.firstTextBaseline){
                Text(rooms[selectedRoom]).font(.system(size:30,weight:.semibold,design:.serif))
                Spacer()
                if selectedRoom>=estate.unlocked {Label("Locked",systemImage:"lock.fill").foregroundStyle(gold)}
            }
            let owned=estate.ledger.purchases.filter{$0.room==selectedRoom}
            EstateRoomScene(index:selectedRoom,purchases:owned)
            if selectedRoom>=estate.unlocked {
                card{Label("Unlocks in \(Calendar.current.monthSymbols[selectedRoom]) 2027",systemImage:"lock.fill").foregroundStyle(gold)}
            } else {
                HStack {
                    Text("\(owned.count) collected items").foregroundStyle(.secondary)
                    Spacer()
                    Button("Furnish this room"){tab="Catalogue"}.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink)
                }
                if owned.isEmpty {
                    card{Text("Your room is ready to furnish. Earn Quills by completing quests, then visit the Catalogue.").foregroundStyle(.secondary)}
                } else {
                    Text("Room collection").font(.title2.bold())
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:120))],spacing:10){
                        ForEach(owned){p in card{
                            VStack(alignment:.leading,spacing:8){
                                Image(systemName:catalog.first{$0.name==p.item}?.icon ?? "book").font(.title).foregroundStyle(gold)
                                Text(p.item).font(.subheadline)
                            }
                        }}
                    }
                }
            }
        }
    }
    var mansionMap:some View {
        VStack(alignment:.leading,spacing:20){
            HStack {
                Label("\(estate.unlocked) of 12 rooms open",systemImage:"door.left.hand.open").foregroundStyle(gold)
                Spacer()
                Text("\(estate.ledger.purchases.count) collected items").foregroundStyle(.secondary)
            }
            ProgressView(value:Double(estate.unlocked),total:12).tint(gold)
            floorMap("Ground floor",indices:[0,1,3,4,5,9])
            floorMap("Upper floor",indices:[2,6,7,8,10,11])
            Text("Tap any room to inspect its interior. Locked rooms can be previewed, but cannot be furnished until their month.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    func floorMap(_ name:String,indices:[Int])->some View {
        VStack(alignment:.leading,spacing:8){
            Text(name).font(.system(size:25,weight:.semibold,design:.serif))
            VStack(spacing:3){
                HStack(spacing:3){ForEach(Array(indices.prefix(3)),id:\.self){i in mapRoom(i)}}
                HStack {
                    Image(systemName:"stairs").foregroundStyle(gold)
                    Spacer()
                    Text("Central gallery").font(.caption.weight(.medium)).tracking(1)
                    Spacer()
                    Image(systemName:"stairs").foregroundStyle(gold)
                }.padding(.horizontal,12).frame(height:32).background(Color(red:0.29,green:0.23,blue:0.17))
                HStack(spacing:3){ForEach(Array(indices.suffix(3)),id:\.self){i in mapRoom(i)}}
            }.padding(4).background(gold.opacity(0.65)).clipShape(RoundedRectangle(cornerRadius:9))
        }
    }
    func mapRoom(_ i:Int)->some View {
        let open=i<estate.unlocked
        let owned=estate.ledger.purchases.filter{$0.room==i}
        return Button {selectedRoom=i;tab="Mansion"} label:{
            VStack(alignment:.leading,spacing:4){
                EstateRoomScene(index:i,purchases:owned)
                    .overlay(alignment:.topTrailing){
                        if !open {Image(systemName:"lock.fill").font(.caption).padding(6).background(.black.opacity(0.8),in:Circle()).foregroundStyle(gold).padding(4)}
                    }.opacity(open ? 1:0.53)
                Text(rooms[i]).font(.caption.weight(.semibold)).lineLimit(2)
                Text(open ? "\(owned.count) items":Calendar.current.monthSymbols[i]).font(.caption2).foregroundStyle(open ? gold:.secondary)
            }.padding(6).frame(maxWidth:.infinity,alignment:.leading).background(panel)
        }.buttonStyle(.plain).accessibilityLabel("\(rooms[i]), \(open ? "unlocked":"locked")")
    }
    var shop:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Picker("Furnish room",selection:$selectedRoom){ForEach(0..<estate.unlocked,id:\.self){Text(rooms[$0]).tag($0)}}.pickerStyle(.menu).tint(gold)
                Spacer()
                Button("View room"){tab="Mansion"}.buttonStyle(.bordered).tint(gold)
            }
            EstateRoomScene(index:selectedRoom,purchases:estate.ledger.purchases.filter{$0.room==selectedRoom})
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
