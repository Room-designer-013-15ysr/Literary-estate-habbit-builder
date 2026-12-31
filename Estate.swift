import SwiftUI
import UIKit
import SceneKit

struct Quest: Identifiable, Codable, Hashable {
    var id = UUID().uuidString
    var title: String
    var group: String
    var points: Int
    var photo: Bool
    var weekdays: [Int]? = nil
}
struct HabitRoutine: Codable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var bonus: Int = 20
}
struct AuthorProfile: Codable, Equatable {
    var skin = 1
    var hair = 0
    var outfit = 0
    var style = 0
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
    var routines: [HabitRoutine]? = nil
    var author: AuthorProfile? = nil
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
        if ledger.routines == nil { ledger.routines = [.init(id:"Morning",title:"Morning"),.init(id:"Evening",title:"Evening")] }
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
    var routines: [HabitRoutine] { ledger.routines ?? [] }
    func scheduled(_ date: Date) -> [Quest] {
        let weekday=calendar.component(.weekday,from:date)
        return ledger.quests.filter { $0.weekdays?.contains(weekday) ?? true }
    }
    var day: Day { ledger.days[today] ?? Day(planned:scheduled(Date())) }
    func updatePlan() {
        var d=day
        let completed=d.planned.filter { q in d.entries.contains { $0.quest == q.id } }
        d.planned=completed+scheduled(Date()).filter { q in !completed.contains { $0.id==q.id } }
        ledger.days[today]=d;save()
    }
    func upsert(_ q:Quest) { ledger.quests.removeAll{$0.id==q.id};ledger.quests.append(q);updatePlan() }
    func upsertRoutine(_ r:HabitRoutine) {
        var rs=routines;rs.removeAll{$0.id==r.id};rs.append(r);ledger.routines=rs;save()
    }
    func removeRoutine(_ r:HabitRoutine) {
        ledger.routines=routines.filter{$0.id != r.id}
        for i in ledger.quests.indices where ledger.quests[i].group==r.id {ledger.quests[i].group="Daytime"}
        updatePlan()
    }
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
                var d=ledger.days[k] ?? Day(planned:scheduled(cursor))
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
        if ledger.days[current]==nil { ledger.days[current]=Day(planned:scheduled(Date())) }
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
        for routine in routines {
            let group=routine.id
            let qs=d.planned.filter{$0.group==group}
            if !qs.isEmpty && qs.allSatisfy({ q in d.entries.contains{$0.quest==q.id}}) && !d.bonuses.contains(group) {
                d.bonuses.insert(group);ledger.quills+=routine.bonus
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
    func add(_ q: Quest) { upsert(q) }
    func remove(_ q: Quest) { ledger.quests.removeAll{$0.id==q.id};updatePlan() }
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

struct EstateRoom3D: UIViewRepresentable {
    let index:Int
    let purchases:[Purchase]
    let unlocked:Int
    let author:AuthorProfile
    let firstPerson:Bool
    let movement:CGSize
    var onDoor:(Int)->Void
    func makeCoordinator()->Coordinator { Coordinator() }
    func makeUIView(context:Context)->SCNView {
        let view=SCNView()
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond=30
        view.allowsCameraControl=false
        view.isPlaying=true
        let c=context.coordinator
        c.view=view
        view.addGestureRecognizer(UIPanGestureRecognizer(target:c,action:#selector(Coordinator.pan(_:))))
        c.configure(self)
        c.timer=Timer.scheduledTimer(withTimeInterval:1.0/30.0,repeats:true){ [weak c] _ in
            Task { @MainActor in c?.tick() }
        }
        return view
    }
    func updateUIView(_ view:SCNView,context:Context){context.coordinator.configure(self)}
    static func dismantleUIView(_ uiView:SCNView,coordinator:Coordinator){coordinator.timer?.invalidate();coordinator.timer=nil}

    @MainActor final class Coordinator: NSObject {
        weak var view: SCNView?
        var scene = SCNScene()
        var camera = SCNNode()
        var walls: [SCNNode] = []
        var timer:Timer?
        var player=SCNNode()
        var leftLeg=SCNNode(),rightLeg=SCNNode(),leftArm=SCNNode(),rightArm=SCNNode()
        var yaw:Float=0
        var pitch:Float=0
        var stride:Float=0
        var position=SCNVector3(0,0,1.8)
        var movement=CGSize.zero
        var firstPerson=false
        var unlocked=1
        var author=AuthorProfile()
        var onDoor:((Int)->Void)?
        var transitioning=false
        var obstacles:[CGRect]=[]
        func photo(_ name:String)->UIImage? {
            guard let url=Bundle.main.url(forResource:name,withExtension:"jpg",subdirectory:"EstateAssets") else{return nil}
            return UIImage(contentsOfFile:url.path)
        }
        func normalMap(_ name:String)->UIImage? {
            for ext in ["jpg","jpeg","png"] {
                if let url=Bundle.main.url(forResource:name+"_normal",withExtension:ext,subdirectory:"EstateAssets"),let image=UIImage(contentsOfFile:url.path){return image}
            };return nil
        }
        func realModel(_ name:String, _ parent:SCNNode, width:Float, height:Float, depth:Float)->Bool {
            guard let url=Bundle.main.url(forResource:name,withExtension:"usdz",subdirectory:"EstateAssets"),
                  let model=try? SCNScene(url:url,options:nil) else{return false}
            let container=SCNNode()
            for node in model.rootNode.childNodes {container.addChildNode(node.clone())}
            let (lo,hi)=container.boundingBox
            let size=SCNVector3(hi.x-lo.x,hi.y-lo.y,hi.z-lo.z)
            guard size.x>0,size.y>0,size.z>0 else{return false}
            let scale=min(width/size.x,min(height/size.y,depth/size.z))
            container.scale=SCNVector3(scale,scale,scale)
            container.position=SCNVector3(-(lo.x+hi.x)*scale/2,-lo.y*scale,-(lo.z+hi.z)*scale/2)
            parent.addChildNode(container)
            return true
        }
        func furnish(_ name:String,_ p:SCNNode,_ w:Float,_ h:Float,_ d:Float, fallback:()->Void){
            if !realModel(name,p,width:w,height:h,depth:d){fallback()}
        }
        var currentIndex = -1
        var signature = ""
        var root: SCNNode { scene.rootNode }
        let goldColor: UInt32 = 0xB99652
        let wallColors: [UInt32] = [0x52665B,0x565267,0x78615F,0x777358,0x754E45,0x547860,0x4D6171,0x756B59,0x526454,0x826452,0x666373,0x686074]
        func v(_ x: CGFloat,_ y: CGFloat,_ z: CGFloat) -> SCNVector3 { SCNVector3(Float(x),Float(y),Float(z)) }
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:1)
        }
        func mat(_ hex: UInt32, rough: Double = 0.65, metal: Double = 0) -> SCNMaterial {
            let m=SCNMaterial();m.lightingModel = .physicallyBased
            m.diffuse.contents=ui(hex);m.roughness.contents=NSNumber(value:rough);m.metalness.contents=NSNumber(value:metal)
            return m
        }
        func wood(_ light: Bool = false) -> SCNMaterial {
            let m=mat(light ? 0x936845:0x503426,rough:0.57)
            if let image=photo(light ? "wood_floor":"walnut") {m.diffuse.contents=image;m.diffuse.wrapS = .repeat;m.diffuse.wrapT = .repeat;return m}
            let format=UIGraphicsImageRendererFormat();format.scale=1
            let renderer=UIGraphicsImageRenderer(size:CGSize(width:256,height:256),format:format)
            var seed:UInt64 = 19
            let img=renderer.image{ctx in
                let g=ctx.cgContext
                g.setFillColor(ui(light ? 0x8e6445:0x523729).cgColor)
                g.fill(CGRect(x:0,y:0,width:256,height:256))
                for i in 0..<174 {
                    seed=seed &* 6364136223846793005 &+ 1
                    let y=CGFloat(i)*1.5
                    let shade:UInt32 = seed%3==0 ? (light ? 0xb3875c:0x765036):(light ? 0x64442f:0x34231c)
                    g.setStrokeColor(ui(shade).withAlphaComponent(0.16+CGFloat(seed%7)*0.035).cgColor)
                    g.setLineWidth(0.6+CGFloat(seed%3)*0.25)
                    g.move(to:CGPoint(x:0,y:y))
                    g.addCurve(to:CGPoint(x:256,y:y+CGFloat(seed%5)),control1:CGPoint(x:80,y:y-3),control2:CGPoint(x:178,y:y+4));g.strokePath()
                }
            }
            m.diffuse.contents=img;m.diffuse.wrapS = .repeat;m.diffuse.wrapT = .repeat
            return m
        }
        func add(_ geo:SCNGeometry,_ m:SCNMaterial,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,to parent:SCNNode?=nil) -> SCNNode {
            geo.materials=[m];let n=SCNNode(geometry:geo);n.position=v(x,y,z);(parent ?? root).addChildNode(n);return n
        }
        @discardableResult func box(_ w:CGFloat,_ h:CGFloat,_ d:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ m:SCNMaterial,edge:CGFloat=0.012,to parent:SCNNode?=nil)->SCNNode {
            add(SCNBox(width:w,height:h,length:d,chamferRadius: min(edge,min(w,min(h,d))/2)),m,x,y,z,to:parent)
        }
        @discardableResult func cyl(_ r:CGFloat,_ h:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ m:SCNMaterial,to parent:SCNNode?=nil)->SCNNode {
            add(SCNCylinder(radius:r,height:h),m,x,y,z,to:parent)
        }
        @discardableResult func sphere(_ r:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ m:SCNMaterial,to parent:SCNNode?=nil)->SCNNode {
            add(SCNSphere(radius:r),m,x,y,z,to:parent)
        }
        func group(_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,angle:Float=0,to parent:SCNNode?=nil)->SCNNode {
            let n=SCNNode();n.position=v(x,y,z);n.eulerAngles.y=angle;(parent ?? root).addChildNode(n);return n
        }
        func legs(_ w:CGFloat,_ d:CGFloat,_ h:CGFloat,_ m:SCNMaterial,_ p:SCNNode) {
            for x in [-w/2,w/2] {for z in [-d/2,d/2] {
                box(0.10,h,0.10,x,h/2,z,m,edge:0.018,to:p)
            }}
        }
        func drawBooks(_ count:Int,_ p:SCNNode,_ y:CGFloat,_ x:CGFloat,_ z:CGFloat) {
            let tinted:[UInt32]=[0x694047,0x37584b,0x36495e,0x9a7541,0x5b435c,0x5a7376,0x793f35,0x43574b]
            let brass=mat(goldColor,rough:0.42,metal:0.54)
            let paper=mat(0xd1c3a8,rough:0.91)
            for i in 0..<min(8,count) {
                let h:CGFloat=0.34+CGFloat(i%3)*0.055
                let bx=x+CGFloat(i)*0.17
                let book=mat(tinted[i],rough:0.88)
                box(0.145,h,0.26,bx,y+h/2,z,book,edge:0.009,to:p)
                box(0.112,h-0.035,0.018,bx,y+h/2,z-0.134,paper,edge:0,to:p)
                for f in [0.18,0.76] {box(0.12,0.013,0.01,bx,y+h*CGFloat(f),z+0.135,brass,edge:0,to:p)}
            }
        }
        func bookcase(_ p:SCNNode,_ count:Int,_ walnut:SCNMaterial,_ brass:SCNMaterial) {
            box(1.65,2.72,0.09,0,1.36,-0.30,walnut,to:p)
            for x in [CGFloat(-0.84),CGFloat(0.84)] {box(0.12,2.8,0.65,x,1.4,0,walnut,to:p)}
            for i in 0..<6 {box(1.68,0.085,0.65,0,0.10+CGFloat(i)*0.52,0,walnut,to:p)}
            box(1.93,0.15,0.75,0,2.82,0,walnut,edge:0.028,to:p)
            box(1.93,0.12,0.75,0,0.08,0,walnut,edge:0.022,to:p)
            for x in [CGFloat(-0.84),CGFloat(0.84)] {box(0.038,2.47,0.025,x,1.45,0.337,brass,to:p)}
            drawBooks(count,p,0.67,-0.65,0.14)
        }
        func desk(_ p:SCNNode,_ walnut:SCNMaterial,_ brass:SCNMaterial) {
            box(2.15,0.13,1.12,0,0.96,0,walnut,edge:0.035,to:p)
            box(1.80,0.022,0.88,0,1.034,0,mat(0x42584b,rough:0.86),edge:0.012,to:p)
            for x in [CGFloat(-0.69),CGFloat(0.69)] {
                box(0.57,0.83,0.92,x,0.46,0,walnut,edge:0.02,to:p)
                for i in 0..<3 {
                    let y=0.23+CGFloat(i)*0.23
                    box(0.47,0.19,0.045,x,y,0.49,walnut,to:p)
                    box(0.15,0.025,0.05,x,y,0.53,brass,edge:0.01,to:p)
                }
            }
            box(0.79,0.14,0.92,0,0.84,0,walnut,to:p)
            box(0.16,0.026,0.045,0,0.84,0.50,brass,to:p)
        }
        func seating(_ p:SCNNode,_ width:CGFloat,_ shade:UInt32,_ walnut:SCNMaterial) {
            let fabric=mat(shade,rough:0.96)
            let trim=mat(shade & 0xf0f0f0,rough:0.9)
            legs(width-0.25,0.66,0.17,walnut,p)
            box(width,0.23,0.90,0,0.28,0,fabric,edge:0.07,to:p)
            box(width-0.33,0.17,0.71,0,0.46,0.06,fabric,edge:0.075,to:p)
            let back=box(width-0.17,0.62,0.19,0,0.79,-0.36,fabric,edge:0.08,to:p)
            back.eulerAngles.x = -0.11
            for x in [-width/2+0.10,width/2-0.10] {
                box(0.20,0.31,0.93,x,0.58,0,fabric,edge:0.10,to:p)
                box(0.045,0.075,0.62,x,0.42,0.02,trim,edge:0.01,to:p)
            }
            let n=width>2 ? 3:1
            if n>1 {for i in 1..<n {box(0.012,0.006,0.65,-width/2+0.20+CGFloat(i)*(width-0.4)/CGFloat(n),0.55,0.06,trim,to:p)}}
            for i in 0..<(n*2) {sphere(0.018,-width/2+0.24+CGFloat(i)*(width-0.48)/CGFloat(max(1,n*2-1)),0.81,-0.255,trim,to:p)}
        }
        func tea(_ p:SCNNode,_ height:CGFloat,_ brass:SCNMaterial) {
            let modelGroup=group(0,height,0,to:p)
            if realModel("tea",modelGroup,width:0.62,height:0.28,depth:0.46){return}
            let porcelain=mat(0xe8dfce,rough:0.22)
            cyl(0.24,0.025,0,height,0,brass,to:p)
            sphere(0.11,-0.07,height+0.115,0,porcelain,to:p)
            cyl(0.065,0.025,-0.07,height+0.224,0,porcelain,to:p)
            sphere(0.025,-0.07,height+0.25,0,brass,to:p)
            let spout=add(SCNCone(topRadius:0.017,bottomRadius:0.040,height:0.14),porcelain,-0.205,height+0.14,0,to:p);spout.eulerAngles.z=0.9
            let handle=add(SCNTorus(ringRadius:0.065,pipeRadius:0.012),porcelain,0.045,height+0.12,0,to:p);handle.eulerAngles.x=Float.pi/2
            cyl(0.064,0.012,0.12,height+0.025,0.06,porcelain,to:p)
            add(SCNCone(topRadius:0.041,bottomRadius:0.031,height:0.06),porcelain,0.12,height+0.064,0.06,to:p)
        }
        func buildWall(_ x:CGFloat,_ z:CGFloat,_ angle:Float,_ length:CGFloat,_ m:SCNMaterial,_ walnut:SCNMaterial,_ trim:SCNMaterial,_ window:Bool=false)->SCNNode {
            let p=group(x,0,z,angle:angle)
            box(length,3.55,0.13,0,1.78,0,m,to:p)
            box(length,0.91,0.15,0,0.46,0.08,walnut,to:p)
            for i in 0..<Int(length) {
                let bx = -length/2 + CGFloat(i)+0.48
                box(0.83,0.65,0.023,bx,0.48,0.173,trim,to:p)
                box(0.75,0.57,0.032,bx,0.48,0.192,walnut,to:p)
            }
            box(length,0.075,0.21,0,0.96,0.08,trim,to:p)
            box(length,0.11,0.22,0,0.07,0.08,walnut,to:p)
            box(length,0.095,0.22,0,3.46,0.08,trim,to:p)
            if window {
                let glass=mat(0x91aab0,rough:0.27,metal:0.10)
                box(1.9,1.84,0.16,0,2.0,0.10,walnut,to:p)
                box(1.73,1.67,0.025,0,2.0,0.192,glass,to:p)
                for dx in [CGFloat(-0.29),CGFloat(0.29)] {box(0.045,1.67,0.045,dx,2.0,0.225,walnut,to:p)}
                box(1.73,0.055,0.045,0,2,0.225,walnut,to:p)
                box(2.1,0.09,0.35,0,1.06,0.15,trim,to:p)
            }
            return p
        }
        func createRoom(_ idx:Int,purchases:[Purchase]) {
            scene=SCNScene();walls=[];obstacles=[]
            scene.background.contents=ui(0x171e1b)
            let owned=Set(purchases.map(\.item))
            let count=purchases.filter{ p in catalog.contains{$0.name==p.item && $0.book}}.count
            let walnut=wood(), oak=wood(true), brass=mat(goldColor,rough:0.34,metal:0.66), trim=mat(0xa3845d,rough:0.55)
            box(10.25,0.22,7.25,0,-0.13,0,walnut,edge:0.025)
            let floor=SCNMaterial();floor.lightingModel = .physicallyBased
            if let image=photo("wood_floor"){floor.diffuse.contents=image}else{floor.diffuse.contents=ui(0x79573e)}
            floor.diffuse.wrapS = .repeat;floor.diffuse.wrapT = .repeat
            floor.diffuse.contentsTransform=SCNMatrix4MakeScale(3,3,1)
            if let normal=normalMap("wood_floor"){floor.normal.contents=normal;floor.normal.wrapS = .repeat;floor.normal.wrapT = .repeat;floor.normal.contentsTransform=SCNMatrix4MakeScale(3,3,1)}
            floor.roughness.contents=0.68
            box(10.0,0.035,7.0,0,0,0,floor,edge:0)
            let wallMat=mat(wallColors[max(0,min(idx,11))],rough:0.83)
            if let normal=normalMap("plaster"){wallMat.normal.contents=normal;wallMat.normal.intensity=0.4;wallMat.normal.wrapS = .repeat;wallMat.normal.wrapT = .repeat}
            for sign in [-1,1] {
                let z=CGFloat(sign)*3.53
                let angle:Float=sign<0 ? 0:Float.pi
                for x in [-3.06,3.06] {walls.append(buildWall(CGFloat(x),z,angle,4.02,wallMat,walnut,trim))}
                box(2.13,0.96,0.13,0,3.05,z,wallMat)
                for x in [-1.06,1.06] {box(0.16,2.58,0.30,CGFloat(x),1.29,z,walnut)}
                box(2.28,0.17,0.30,0,2.60,z,walnut)
                let destination=idx+(sign<0 ? 1:-1)
                if destination<0 || destination>=unlocked {
                    box(1.93,2.45,0.14,0,1.22,z,walnut)
                    sphere(0.05,0.73,1.05,z+CGFloat(-sign)*0.10,brass)
                } else {
                    box(2.0,0.10,1.2,0,-0.05,z+CGFloat(sign)*0.45,oak)
                    for x in [-1.05,1.05] {box(0.12,2.45,1.1,CGFloat(x),1.22,z+CGFloat(sign)*0.5,wallMat)}
                }
            }
            walls.append(buildWall(-5.06,0,Float.pi/2,7.12,wallMat,walnut,trim,true))
            walls.append(buildWall(5.06,0,-Float.pi/2,7.12,wallMat,walnut,trim,true))
            box(10.25,0.12,7.25,0,3.57,0,mat(0xe2d9c7),edge:0)
            if owned.contains("Walnut bookcase"){let p=group(-3.72,0,-2.82);furnish("bookcase",p,1.9,2.8,0.8){bookcase(p,0,walnut,brass)};if count>0 {drawBooks(count,p,0.7,-0.66,0.15)};obstacles.append(CGRect(x:-4.7,y:-3.3,width:1.95,height:0.9))}
            else if count>0 {
                let p=group(-3.72,0,-2.78)
                legs(1.45,0.42,0.68,walnut,p);box(1.66,0.075,0.60,0,0.72,0,walnut,to:p);drawBooks(count,p,0.77,-0.66,0.08)
            }
            if owned.contains("Mahogany desk"){let p=group(-3.0,0,1.76,angle:0.16);furnish("desk",p,2.1,1.0,1.2){desk(p,walnut,brass)};obstacles.append(CGRect(x:-4.1,y:1.1,width:2.2,height:1.4))}
            if owned.contains("Vintage sofa"){let p=group(-3.0,0,-0.5,angle:Float.pi/2);furnish("sofa",p,2.6,1.4,1.1){seating(p,2.6,0x78444c,walnut)};obstacles.append(CGRect(x:-3.6,y:-1.85,width:1.2,height:2.7))}
            if owned.contains("Velvet armchair"){let p=group(2.73,0,2.07,angle:-0.50);furnish("chair",p,1.15,1.3,1.15){seating(p,1.10,0x385b50,walnut)};obstacles.append(CGRect(x:2.1,y:1.4,width:1.3,height:1.3))}
            if owned.contains("Reading lamp"){
                let p=group(4.06,0,2.30)
                cyl(0.24,0.06,0,0.08,0,brass,to:p);cyl(0.026,1.48,0,0.81,0,brass,to:p)
                add(SCNCone(topRadius:0.18,bottomRadius:0.34,height:0.34),mat(0xd6be91,rough:0.9),0,1.67,0,to:p)
                let l=SCNNode();let light=SCNLight();light.type = .omni;light.color=ui(0xffda9f);light.intensity=62;light.attenuationEndDistance=3.5;l.light=light;l.position=v(0,1.56,0);p.addChildNode(l)
            }
            if owned.contains("Writing cabinet") {
                let p=group(3.88,0,-2.82)
                if !realModel("cabinet",p,width:1.38,height:2.4,depth:0.84) {
                box(1.22,2.20,0.69,0,1.11,0,walnut,to:p)
                box(1.38,0.13,0.78,0,2.25,0,walnut,edge:0.025,to:p)
                for x in [CGFloat(-0.29),CGFloat(0.29)] {
                    box(0.53,1.50,0.05,x,1.42,0.38,trim,to:p)
                    box(0.45,1.40,0.065,x,1.42,0.41,walnut,to:p)
                    sphere(0.035,x>0 ? x-0.18:x+0.18,1.4,0.46,brass,to:p)
                }
                for i in 0..<2 {let y=0.25+CGFloat(i)*0.22;box(1.12,0.19,0.06,0,y,0.39,walnut,to:p);box(0.18,0.026,0.05,0,y,0.44,brass,to:p)}
                }
                obstacles.append(CGRect(x:3.12,y:-3.3,width:1.5,height:1.0))
            }
                // End cabinet fallback.
            if owned.contains("Grand piano") {
                let p=group(2.12,0,-1.83,angle:0.45)
                obstacles.append(CGRect(x:1.2,y:-3.05,width:1.95,height:2.35))
                let black=mat(0x262323,rough:0.29),ivory=mat(0xe5dfd0,rough:0.35)
                for (x,z) in [(CGFloat(-0.66),CGFloat(0.55)),(0.66,0.55),(0.32,-1.00)]{cyl(0.055,0.78,x,0.39,z,black,to:p)}
                box(1.53,0.27,1.10,0,0.94,0.12,black,edge:0.10,to:p)
                box(1.32,0.25,1.07,0.09,0.94,-0.65,black,edge:0.12,to:p)
                box(1.57,0.06,1.83,0.01,1.10,-0.32,black,edge:0.045,to:p)
                box(1.43,0.08,0.34,0,0.85,0.72,black,edge:0.015,to:p)
                for i in 0..<22 {let x = -0.68+CGFloat(i)*0.061;box(0.056,0.04,0.27,x,0.91,0.74,ivory,edge:0.002,to:p);if i%7 != 2 && i%7 != 6 && i<21{box(0.032,0.05,0.15,x+0.029,0.95,0.68,black,to:p)}}
                let stool=group(0,0,1.28,to:p);legs(0.65,0.32,0.49,black,stool);box(0.78,0.11,0.45,0,0.55,0,black,edge:0.05,to:stool)
            }
            if owned.contains("Porcelain tea service") {
                if owned.contains("Mahogany desk"){tea(group(-3.0,0,1.76,angle:0.16),1.06,brass)}
                else {
                    let p=group(0,0,2.22)
                    cyl(0.44,0.08,0,0.64,0,walnut,to:p);cyl(0.065,0.58,0,0.33,0,walnut,to:p);cyl(0.28,0.07,0,0.07,0,walnut,to:p);tea(p,0.69,brass)
                }
            }
            if owned.contains("Framed landscape") {
                let p=group(-2.02,2.05,-3.35,to:nil)
                box(0.91,0.70,0.06,0,0,0,brass,to:p)
                let renderer=UIGraphicsImageRenderer(size:CGSize(width:180,height:130))
                let art=renderer.image{ctx in
                    let g=ctx.cgContext;g.setFillColor(ui(0x899fa6).cgColor);g.fill(CGRect(x:0,y:0,width:180,height:130))
                    let hills:[(UInt32,[CGPoint])]=[(0x61775b,[CGPoint(x:0,y:85),CGPoint(x:50,y:38),CGPoint(x:102,y:71),CGPoint(x:180,y:37),CGPoint(x:180,y:130),CGPoint(x:0,y:130)]),(0x9c9a6b,[CGPoint(x:0,y:100),CGPoint(x:63,y:90),CGPoint(x:124,y:104),CGPoint(x:180,y:75),CGPoint(x:180,y:130),CGPoint(x:0,y:130)])]
                    for (hex,pts) in hills{g.setFillColor(ui(hex).cgColor);g.beginPath();g.addLines(between:pts);g.closePath();g.fillPath()}
                }
                let painting=mat(0xffffff,rough:0.95);painting.diffuse.contents=art
                box(0.81,0.60,0.025,0,0,0.045,painting,to:p)
                // Attach the artwork to the back wall so it hides along with it.
                // Artwork stays attached to the fixed wall position.
            }
            if owned.contains("Grand chandelier") {
                let p=group(0,0,0)
                cyl(0.023,0.36,0,3.25,0,brass,to:p);sphere(0.09,0,3.02,0,brass,to:p)
                let ring=add(SCNTorus(ringRadius:0.43,pipeRadius:0.018),brass,0,2.98,0,to:p)
                ring.eulerAngles.x=0
                for i in 0..<6 {
                    let a=CGFloat(i)*CGFloat.pi/3,x=cos(a)*0.43,z=sin(a)*0.43
                    cyl(0.017,0.31,x,3.12,z,brass,to:p)
                    cyl(0.038,0.12,x,3.31,z,mat(0xe3cfa8,rough:0.46),to:p)
                    sphere(0.026,x,3.39,z,mat(0xffd88e,rough:0.3),to:p)
                }
            }
            let ambient=SCNNode();let a=SCNLight();a.type = .ambient;a.color=ui(0xc4c5bd);a.intensity=360;ambient.light=a;root.addChildNode(ambient)
            let key=SCNNode();let k=SCNLight();k.type = .directional;k.color=ui(0xffe0b4);k.intensity=1040;k.castsShadow=true;k.shadowMapSize=CGSize(width:1024,height:1024);k.shadowRadius=4;k.shadowColor=UIColor.black.withAlphaComponent(0.55);key.light=k;key.eulerAngles=v(-0.95,-0.7,0);root.addChildNode(key)
            let fill=SCNNode();let f=SCNLight();f.type = .directional;f.color=ui(0xbdcedc);f.intensity=350;fill.light=f;fill.eulerAngles=v(-0.5,2.1,0);root.addChildNode(fill)
            camera=SCNNode();camera.camera=SCNCamera();camera.camera?.usesOrthographicProjection=false;camera.camera?.fieldOfView=66
            camera.camera?.zNear=0.1;camera.camera?.zFar=100
            root.addChildNode(camera);buildAuthor();view?.scene=scene;view?.pointOfView=camera;updateCamera()
        }
        func buildAuthor(){
            player.removeFromParentNode()
            player=group(0,0,0)
            let skin=mat([0xf0c5aa,0xc99a77,0x936346,0x573c30][max(0,min(3,author.skin))],rough:0.8)
            let hair=mat([0x30231d,0x76523b,0xb59658,0x231f1e][max(0,min(3,author.hair))])
            let outfit=mat([0x263a36,0x483b44,0x635341,0x28334b][max(0,min(3,author.outfit))])
            let trousers=mat(0x282a2c), shoes=mat(0x342720), shirt=mat(0xe5d9c4)
            func oval(_ r:CGFloat,_ x:CGFloat,_ y:CGFloat,_ z:CGFloat,_ sx:Float,_ sy:Float,_ sz:Float,_ m:SCNMaterial,_ parent:SCNNode){
                let n=sphere(r,x,y,z,m,to:parent);n.scale=SCNVector3(sx,sy,sz)
            }
            oval(0.26,0,1.28,0,0.88,1.26,0.52,outfit,player)
            box(0.32,0.20,0.20,0,0.98,0,trousers,edge:0.06,to:player)
            cyl(0.055,0.13,0,1.59,0,skin,to:player)
            oval(0.125,0,1.72,0,0.86,1.18,0.86,skin,player)
            oval(0.13,0,1.79,-0.018,0.91,author.style==1 ? 0.76:0.54,0.90,hair,player)
            for x in [-0.048,0.048] {oval(0.012,CGFloat(x),1.739,0.099,1,0.55,0.5,mat(0x292520),player)}
            oval(0.025,0,1.711,0.107,0.58,0.85,1,skin,player)
            box(0.09,0.019,0.006,0,1.676,0.097,mat(0x8a534b),edge:0.005,to:player)
            if author.style==0 {box(0.12,0.24,0.025,0,1.43,0.136,shirt,edge:0.015,to:player)}
            leftLeg=group(-0.093,0.96,0,to:player);rightLeg=group(0.093,0.96,0,to:player)
            for leg in [leftLeg,rightLeg] {
                oval(0.09,0,-0.22,0,0.92,2.8,0.95,trousers,leg)
                oval(0.074,0,-0.66,0,0.8,2.4,0.85,trousers,leg)
                box(0.14,0.11,0.25,0,-0.88,0.05,shoes,edge:0.04,to:leg)
            }
            leftArm=group(-0.252,1.49,0,to:player);rightArm=group(0.252,1.49,0,to:player)
            for arm in [leftArm,rightArm] {
                oval(0.075,0,-0.15,0,0.86,2.7,0.85,outfit,arm)
                oval(0.062,0,-0.42,0,0.8,1.85,0.8,outfit,arm)
                oval(0.05,0,-0.55,0,0.75,1.2,0.6,skin,arm)
            }
            player.position=position;player.eulerAngles.y=yaw
        }
        func configure(_ new:EstateRoom3D){
            let previous=currentIndex
            movement=new.movement;firstPerson=new.firstPerson;unlocked=new.unlocked;onDoor=new.onDoor
            let s=new.purchases.map(\.item).sorted().joined(separator:"|")+"|"+String(new.unlocked)
            let appearanceChanged=author != new.author;author=new.author
            if currentIndex != new.index || signature != s {
                if previous != new.index {
                    position=SCNVector3(0,0,previous<0 ? 1.6 : (new.index>previous ? 2.65 : -2.65))
                    yaw=new.index>previous ? Float.pi:0
                }
                currentIndex=new.index;signature=s;transitioning=false
                createRoom(new.index,purchases:new.purchases)
            } else if appearanceChanged {buildAuthor()}
            updateCamera()
        }
        func blocked(_ x:Float,_ z:Float)->Bool {
            obstacles.contains { $0.insetBy(dx:-0.20,dy:-0.20).contains(CGPoint(x:CGFloat(x),y:CGFloat(z))) }
        }
        func tick(){
            guard !transitioning else{return}
            let a=Float(movement.width),b=Float(-movement.height)
            let active=abs(a)+abs(b)>0.05
            let speed:Float=0.059
            let dx=(sin(yaw)*b+cos(yaw)*a)*speed,dz=(cos(yaw)*b-sin(yaw)*a)*speed
            let x=max(-4.7,min(4.7,position.x+dx))
            let z=position.z+dz
            if !blocked(x,position.z){position.x=x}
            if !blocked(position.x,z){position.z=z}
            if abs(position.z)>3.0 {
                let destination=currentIndex+(position.z<0 ? 1:-1)
                if abs(position.x)<0.76 && destination>=0 && destination<unlocked {
                    if abs(position.z)>3.48 {transitioning=true;onDoor?(destination);return}
                } else {position.z=max(-3.0,min(3.0,position.z))}
            }
            if active {stride+=0.22;let step=sin(stride)*0.43;leftLeg.eulerAngles.x=step;rightLeg.eulerAngles.x = -step;leftArm.eulerAngles.x = -step*0.65;rightArm.eulerAngles.x=step*0.65}
            else {leftLeg.eulerAngles.x=0;rightLeg.eulerAngles.x=0;leftArm.eulerAngles.x=0;rightArm.eulerAngles.x=0}
            updateCamera()
        }
        func updateCamera(){
            player.position=position;player.eulerAngles.y=yaw;player.isHidden=firstPerson
            let fx=sin(yaw),fz=cos(yaw)
            if firstPerson {
                camera.position=SCNVector3(position.x,1.68,position.z)
                camera.look(at:SCNVector3(position.x+fx*6,1.68+pitch*5,position.z+fz*6))
            } else {
                camera.position=SCNVector3(max(-4.85,min(4.85,position.x-fx*2.65)),2.15,max(-3.35,min(3.35,position.z-fz*2.65)))
                camera.look(at:SCNVector3(position.x+fx*1.2,1.34+pitch*2,position.z+fz*1.2))
            }
        }
        @objc func pan(_ g:UIPanGestureRecognizer){
            let d=g.translation(in:g.view)
            yaw-=Float(d.x)*0.008;pitch=max(-0.65,min(0.65,pitch-Float(d.y)*0.004))
            g.setTranslation(.zero,in:g.view);updateCamera()
        }
    }
}

struct EstateExplorer:View {
    @ObservedObject var estate:Estate
    @Binding var room:Int
    @Environment(\.dismiss) var dismiss
    @State private var first=false
    @State private var movement=CGSize.zero
    var body:some View {
        ZStack {
            EstateRoom3D(index:room,purchases:estate.ledger.purchases.filter{$0.room==room},unlocked:estate.unlocked,author:estate.ledger.author ?? AuthorProfile(),firstPerson:first,movement:movement,onDoor:{room=$0})
                .ignoresSafeArea()
            VStack {
                HStack {
                    Button {dismiss()} label:{Label("Exit",systemImage:"xmark")}.buttonStyle(.borderedProminent).tint(.black.opacity(0.75))
                    Spacer()
                    VStack {Text(rooms[room]).font(.title2.weight(.semibold));Text("Room \(room+1) of \(estate.unlocked) open").font(.caption)}.padding(10).background(.black.opacity(0.6),in:RoundedRectangle(cornerRadius:10))
                    Spacer()
                    Button {first.toggle()} label:{Label(first ? "First person":"Third person",systemImage:"person.crop.circle")}.buttonStyle(.borderedProminent).tint(.black.opacity(0.75))
                }
                Spacer()
                HStack(alignment:.bottom) {
                    ZStack {
                        Circle().fill(.black.opacity(0.50)).overlay(Circle().stroke(gold.opacity(0.8),lineWidth:1))
                        Circle().fill(gold.opacity(0.8)).frame(width:42,height:42).offset(x:movement.width*42,y:movement.height*42)
                    }.frame(width:140,height:140).gesture(DragGesture(minimumDistance:0).onChanged {v in
                        let x=v.location.x-70,y=v.location.y-70
                        let magnitude=max(42,hypot(x,y))
                        movement=CGSize(width:x/magnitude,height:y/magnitude)
                    }.onEnded{_ in movement = .zero})
                    Spacer()
                    VStack(alignment:.trailing,spacing:4){
                        Text("Drag the view to turn").font(.caption)
                        Text("Walk through open doorways").font(.caption)
                        if room+1<estate.unlocked {Text("Ahead: \(rooms[room+1])").font(.caption2)}
                        if room>0 {Text("Behind: \(rooms[room-1])").font(.caption2)}
                        if room+1==estate.unlocked && room<11 {Text("Next room opens \(Calendar.current.monthSymbols[room+1])").font(.caption2).foregroundStyle(gold)}
                    }.padding(12).background(.black.opacity(0.65),in:RoundedRectangle(cornerRadius:10))
                }
            }.padding(22)
        }.foregroundStyle(.white).preferredColorScheme(.dark)
    }
}
struct EstateView: View {
    @StateObject var estate=Estate()
    @Environment(\.scenePhase) var phase
    @State var tab="Quests"
    @State var selectedRoom=0
    @State var cameraQuest:Quest?
    @State var editingQuests=false
    @State var exploring=false
    @State var title=""
    @State var group="Morning"
    @State var points=10
    @State var proof=false
    @State var showingError=false
    let tabs=["Quests","Explore","Catalogue","Wardrobe","Journal"]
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
                    HStack {Text(tab).font(.system(size:40,weight:.medium,design:.serif));Spacer();if tab=="Quests" {Button("Edit"){editingQuests=true}.buttonStyle(.bordered).tint(gold)};Text(estate.today).foregroundStyle(gold)}
                    if estate.sale {Label("Surprise auction · 50% off today",systemImage:"sparkles").font(.headline).foregroundStyle(gold).padding().frame(maxWidth:.infinity,alignment:.leading).background(panel,in:RoundedRectangle(cornerRadius:12))}
                    switch tab {
                    case "Explore": mansion
                    case "Wardrobe": wardrobe
                    case "Catalogue": shop
                    case "Journal": journal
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
        .sheet(isPresented:$editingQuests){QuestEditor(estate:estate)}
        .fullScreenCover(isPresented:$exploring){EstateExplorer(estate:estate,room:$selectedRoom)}
    }
    func icon(_ t:String)->String {["Quests":"checkmark.seal","Explore":"building.columns","Wardrobe":"tshirt","Catalogue":"bag","Journal":"book.closed","Routines":"list.bullet.rectangle"][t] ?? "circle"}
    func card<Content:View>(@ViewBuilder _ content:()->Content)->some View {content().padding(18).frame(maxWidth:.infinity,alignment:.leading).background(panel,in:RoundedRectangle(cornerRadius:14))}
    var questGroupIDs: [String] {
        let routineIDs: [String] = estate.routines.map { $0.id }
        let known: [String] = routineIDs + ["Daytime"]
        let knownSet = Set(known)
        let plannedGroups = Set(estate.day.planned.map { $0.group })
        let extras = plannedGroups.subtracting(knownSet).sorted()
        return known + extras
    }
    var questProgress: some View {
        let d = estate.day
        let rest = Binding<Bool>(get: { estate.day.rest }, set: { _ in estate.restToggle() })
        return card {
            Text("\(d.entries.count) / \(d.planned.count) quests completed").font(.title2.bold())
            ProgressView(value: Double(d.entries.count), total: Double(max(1,d.planned.count))).tint(gold)
            Toggle("Planned rest / illness day (no penalties)", isOn: rest).tint(gold)
        }
    }
    func questRow(_ q: Quest) -> some View {
        let done: Bool = estate.day.entries.contains { $0.quest == q.id }
        let symbol: String = done ? "checkmark.circle.fill" : (q.photo ? "camera.fill" : "circle")
        let color: Color = done ? Color.green : gold
        let title: String = done ? "Done" : (q.photo ? "Capture" : "Complete")
        return card {
            HStack {
                Image(systemName: symbol).font(.title2).foregroundStyle(color)
                VStack(alignment: .leading) {
                    Text(q.title).font(.headline)
                    Text(q.photo ? "Camera proof required · date recorded" : "Self-confirmation").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("+\(q.points)").foregroundStyle(gold)
                Button(title) { completeQuest(q) }
                    .buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink).disabled(done)
            }
        }
    }
    func completeQuest(_ q: Quest) {
        if q.photo {
            if UIImagePickerController.isSourceTypeAvailable(.camera) { cameraQuest=q }
            else { estate.message="Camera unavailable on this device." }
        } else { estate.complete(q) }
    }
    func questSection(_ groupID: String) -> some View {
        let name = estate.routines.first { $0.id == groupID }?.title ?? "Standalone habits"
        let planned: [Quest] = estate.day.planned.filter { $0.group == groupID }
        return VStack(alignment: .leading, spacing: 12) {
            Text(name).font(.title2.bold()).foregroundStyle(gold)
            ForEach(planned) { q in questRow(q) }
        }
    }
    var quests: some View {
        VStack(alignment: .leading, spacing: 16) {
            questProgress
            ForEach(questGroupIDs, id: \.self) { groupID in questSection(groupID) }
            Text("Uncompleted quests incur 5 Quills each, plus 20 if fewer than half are completed. The daily deduction is capped at 30. Rest days are exempt. The penalty starts January 1, 2027, and is settled when you reopen the app.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    var mansion:some View {
        VStack(alignment:.leading,spacing:18){
            card {
                Text(rooms[min(selectedRoom,estate.unlocked-1)]).font(.system(size:30,weight:.semibold,design:.serif))
                Text("\(estate.unlocked) of 12 rooms open").foregroundStyle(gold)
                ProgressView(value:Double(estate.unlocked),total:12).tint(gold)
                Button {selectedRoom=min(selectedRoom,estate.unlocked-1);exploring=true} label:{Label("Enter the estate",systemImage:"door.left.hand.open").frame(maxWidth:.infinity)}.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink)
            }
            Text("Walk through your rooms in first or third person. Furniture you purchase appears in the estate.").foregroundStyle(.secondary)
            if Bundle.main.url(forResource:"sofa",withExtension:"usdz",subdirectory:"EstateAssets")==nil {Text("Furniture assets are missing. Rebuild with fetch_assets.py.").foregroundStyle(.orange)}
            Button("Furnish this room"){tab="Catalogue"}.buttonStyle(.bordered).tint(gold)
        }
    }
    var wardrobe:some View {
        let profile=Binding<AuthorProfile>(get:{estate.ledger.author ?? AuthorProfile()},set:{estate.ledger.author=$0;estate.save()})
        return VStack(alignment:.leading,spacing:18){
            card {
                Picker("Skin tone",selection:profile.skin){ForEach(0..<4){i in Text(["Fair","Warm","Brown","Deep"][i]).tag(i)}}.pickerStyle(.segmented)
                Picker("Hair colour",selection:profile.hair){ForEach(0..<4){i in Text(["Dark brown","Chestnut","Blond","Black"][i]).tag(i)}}.pickerStyle(.segmented)
                Picker("Clothing",selection:profile.outfit){ForEach(0..<4){i in Text(["Forest","Burgundy","Tobacco","Navy"][i]).tag(i)}}.pickerStyle(.segmented)
                Picker("Style",selection:profile.style){Text("Tailored").tag(0);Text("Casual").tag(1)}.pickerStyle(.segmented)
                EstateRoom3D(index:0,purchases:[],unlocked:1,author:profile.wrappedValue,firstPerson:false,movement:.zero,onDoor:{_ in})
                    .frame(height:330).clipShape(RoundedRectangle(cornerRadius:12))
                Text("Appearance changes are saved automatically. Drag the preview to turn your author.").font(.caption).foregroundStyle(.secondary)
            }
            Button("Explore the estate"){selectedRoom=min(selectedRoom,estate.unlocked-1);exploring=true}.buttonStyle(.borderedProminent).tint(gold).foregroundStyle(ink)
        }
    }
    var shop:some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                Picker("Furnish room",selection:$selectedRoom){ForEach(0..<estate.unlocked,id:\.self){Text(rooms[$0]).tag($0)}}.pickerStyle(.menu).tint(gold)
                Spacer()
                Button("View room"){exploring=true}.buttonStyle(.bordered).tint(gold)
            }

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
}

struct QuestEditor:View {
    @ObservedObject var estate:Estate
    @Environment(\.dismiss) var dismiss
    @State var quest:Quest?
    @State var routine:HabitRoutine?
    var body:some View {
        NavigationStack {
            List {
                Section("Standalone habits") {
                    ForEach(estate.ledger.quests.filter{q in !estate.routines.contains{$0.id==q.group}}){q in habitRow(q)}
                    Button("Add habit"){quest=Quest(title:"",group:"Daytime",points:10,photo:false)}
                }
                ForEach(estate.routines){r in
                    Section {
                        ForEach(estate.ledger.quests.filter{$0.group==r.id}){q in habitRow(q)}
                        Button("Add habit to routine"){quest=Quest(title:"",group:r.id,points:10,photo:false)}
                        Button("Edit routine"){routine=r}
                        Button("Remove routine (keep habits)",role:.destructive){estate.removeRoutine(r)}
                    } header:{Text("\(r.title) · +\(r.bonus) completion bonus")}
                }
                Button("Add routine"){routine=HabitRoutine(title:"")}
            }.navigationTitle("Edit quests").toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){dismiss()}}}
            .sheet(item:$quest){q in HabitForm(estate:estate,original:q)}
            .sheet(item:$routine){r in RoutineForm(estate:estate,original:r)}
        }
    }
    func habitRow(_ q:Quest)->some View{
        HStack {
            Button {quest=q} label:{VStack(alignment:.leading){Text(q.title);Text("\(q.points) Quills · \(q.photo ? "Camera proof":"Self-confirmed")").font(.caption).foregroundStyle(.secondary)}}.buttonStyle(.plain)
            Spacer()
            Button(role:.destructive){estate.remove(q)}label:{Image(systemName:"trash")}.buttonStyle(.borderless)
        }
    }
}
struct HabitForm:View {
    @ObservedObject var estate:Estate
    @Environment(\.dismiss) var dismiss
    @State var draft:Quest
    init(estate:Estate,original:Quest){self.estate=estate;_draft=State(initialValue:original)}
    var body:some View {
        NavigationStack {
            Form {
                TextField("Habit name",text:$draft.title)
                Picker("Routine",selection:$draft.group){Text("Standalone").tag("Daytime");ForEach(estate.routines){r in Text(r.title).tag(r.id)}}
                Stepper("\(draft.points) Quills",value:$draft.points,in:5...100,step:5)
                Toggle("Require camera proof",isOn:$draft.photo)
                Section("Repeat on"){
                    ForEach(1...7,id:\.self){day in
                        Toggle(Calendar.current.weekdaySymbols[day-1],isOn:Binding(get:{draft.weekdays?.contains(day) ?? true},set:{on in
                            var ds=Set(draft.weekdays ?? Array(1...7));if on {ds.insert(day)}else{ds.remove(day)};draft.weekdays=ds.sorted()
                        }))
                    }
                }
            }.navigationTitle("Habit").toolbar{
                ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("Save"){draft.title=draft.title.trimmingCharacters(in:.whitespacesAndNewlines);estate.upsert(draft);dismiss()}.disabled(draft.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
            }
        }
    }
}
struct RoutineForm:View {
    @ObservedObject var estate:Estate
    @Environment(\.dismiss) var dismiss
    @State var draft:HabitRoutine
    init(estate:Estate,original:HabitRoutine){self.estate=estate;_draft=State(initialValue:original)}
    var body:some View {
        NavigationStack{Form{
            TextField("Routine name",text:$draft.title)
            Stepper("\(draft.bonus) Quills for completing routine",value:$draft.bonus,in:0...100,step:5)
            Text("Save the routine, then add its individual habits on the Edit Quests page.").font(.caption).foregroundStyle(.secondary)
        }.navigationTitle("Routine").toolbar{
            ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
            ToolbarItem(placement:.confirmationAction){Button("Save"){draft.title=draft.title.trimmingCharacters(in:.whitespacesAndNewlines);estate.upsertRoutine(draft);dismiss()}.disabled(draft.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
        }}
    }
}
@main struct LiteraryEstateApp: App {var body:some Scene {WindowGroup{EstateView()}}}
