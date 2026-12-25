import Foundation

/// 常用机场：机票上写的都是当地时间，要知道机场在哪个时区才能换算。
public struct Airport: Equatable {
    public let code: String, city: String, name: String, zone: TimeZone
    /// 例如“东京成田机场”；名字和城市一样时只写一遍
    public var full: String {
        if Language.now == .en, let n = Places.names[code] { return [n.city, n.name, "Airport"].filter { !$0.isEmpty }.joined(separator: " ") }
        return city + name + "机场"
    }

    public static func of(code: String) -> Airport? { byCode[code] }
    /// 按中文城市名找，例如“东京”“东京成田”“东京（羽田）”
    public static func of(city: String) -> Airport? {
        let c = city.filter(\.isLetter); guard c.count >= 2 else { return nil }
        return all.first { c.hasPrefix($0.city) && !$0.name.isEmpty && c.contains($0.name) } ?? all.first { c.hasPrefix($0.city) } ?? all.first { !$0.name.isEmpty && c.hasPrefix($0.name) }
    }

    private static let byCode = Dictionary(uniqueKeysWithValues: all.map { ($0.code, $0) })
    /// 每行一个时区，后面是“代码城市/机场名”
    public static let all: [Airport] = table.split(separator: "\n").flatMap { line -> [Airport] in
        let w = line.split(separator: " "), z = TimeZone(identifier: String(w[0]))!
        return w.dropFirst().map { s in let p = s.dropFirst(3).split(separator: "/"); return Airport(code: String(s.prefix(3)), city: String(p[0]), name: p.count > 1 ? String(p[1]) : "", zone: z) }
    }
    private static let table = """
    Asia/Shanghai PEK北京/首都 PKX北京/大兴 PVG上海/浦东 SHA上海/虹桥 CAN广州/白云 SZX深圳/宝安 TFU成都/天府 CTU成都/双流 CKG重庆/江北 HGH杭州/萧山 XIY西安/咸阳 KMG昆明/长水 NKG南京/禄口 WUH武汉/天河 CSX长沙/黄花 XMN厦门/高崎 TAO青岛/胶东 TSN天津/滨海 CGO郑州/新郑 HAK海口/美兰 SYX三亚/凤凰 URC乌鲁木齐 HRB哈尔滨/太平 SHE沈阳/桃仙 DLC大连/周水子 JJN泉州/晋江 FOC福州/长乐 NNG南宁/吴圩 KWE贵阳/龙洞堡 KWL桂林/两江 LHW兰州/中川 TYN太原/武宿 CGQ长春/龙嘉 HET呼和浩特/白塔 INC银川/河东 XNN西宁/曹家堡 LXA拉萨/贡嘎 SJW石家庄/正定 TNA济南/遥墙 HFE合肥/新桥 KHN南昌/昌北 NGB宁波/栎社 WNZ温州/龙湾 WUX无锡/硕放 CZX常州/奔牛 YNT烟台/蓬莱 WEH威海/大水泊 ZUH珠海/金湾 SWA汕头/潮汕 LJG丽江/三义 DLU大理 JHG西双版纳/嘎洒 MIG绵阳/南郊 YIW义乌 NTG南通/兴东 YTY扬州/泰州 XUZ徐州/观音 LYG连云港/花果山 YNJ延吉/朝阳川 DYG张家界/荷花 ZHA湛江/吴川 BHY北海/福成 YIH宜昌/三峡 XFN襄阳/刘集 LYI临沂/启阳 JNG济宁 WUA乌海 BAV包头/东河 HLD海拉尔 JXA鸡西 MDG牡丹江 JMU佳木斯 HIA淮安/涟水 YNZ盐城/南洋 HSN舟山/普陀山 TXN黄山/屯溪 JZH九寨沟/黄龙 KHG喀什 KRL库尔勒 YIN伊宁 AKU阿克苏 DNH敦煌
    Asia/Tokyo HND东京/羽田 NRT东京/成田 KIX大阪/关西 ITM大阪/伊丹 UKB神户 NGO名古屋/中部 CTS札幌/新千岁 FUK福冈 OKA冲绳/那霸 KOJ鹿儿岛 HIJ广岛 SDJ仙台 KMQ小松 TOY富山 TAK高松 MYJ松山 KCZ高知 TKS德岛 OKJ冈山 KMJ熊本 OIT大分 KMI宫崎 NGS长崎 HSG佐贺 KKJ北九州 HKD函馆 AKJ旭川 KUH钏路 OBO带广 MMB女满别 AOJ青森 AXT秋田 GAJ山形 FKS福岛 KIJ新潟 IBR茨城 FSZ静冈 YGJ米子 TTJ鸟取 IZO出云 UBJ山口/宇部 ISG石垣 MMY宫古 SHM南纪/白滨 TSJ对马 ASJ奄美
    Asia/Seoul ICN首尔/仁川 GMP首尔/金浦 PUS釜山/金海 CJU济州 TAE大邱 CJJ清州
    Asia/Taipei TPE台北/桃园 TSA台北/松山 KHH高雄 RMQ台中 TNN台南 HUN花莲
    Asia/Hong_Kong HKG香港
    Asia/Macau MFM澳门
    Asia/Singapore SIN新加坡/樟宜
    Asia/Bangkok BKK曼谷/素万那普 DMK曼谷/廊曼 HKT普吉 CNX清迈 KBV甲米 USM苏梅岛 HDY合艾 CEI清莱 UTP芭提雅
    Asia/Kuala_Lumpur KUL吉隆坡 PEN槟城 LGK兰卡威 JHB新山
    Asia/Kuching BKI亚庇 KCH古晋
    Asia/Ho_Chi_Minh SGN胡志明市 HAN河内 DAD岘港 CXR芽庄 PQC富国岛
    Asia/Manila MNL马尼拉 CEB宿务 CRK克拉克 MPH长滩岛
    Asia/Jakarta CGK雅加达
    Asia/Makassar DPS巴厘岛
    Asia/Phnom_Penh PNH金边 SAI暹粒
    Asia/Vientiane VTE万象 LPQ琅勃拉邦
    Asia/Yangon RGN仰光
    Asia/Brunei BWN文莱
    Asia/Kolkata DEL新德里 BOM孟买 BLR班加罗尔 MAA金奈 HYD海得拉巴 CCU加尔各答
    Asia/Colombo CMB科伦坡
    Asia/Kathmandu KTM加德满都
    Indian/Maldives MLE马累
    Asia/Dhaka DAC达卡
    Asia/Karachi ISB伊斯兰堡 KHI卡拉奇 LHE拉合尔
    Asia/Dubai DXB迪拜 AUH阿布扎比
    Asia/Qatar DOH多哈
    Asia/Riyadh RUH利雅得 JED吉达
    Asia/Jerusalem TLV特拉维夫
    Europe/Istanbul IST伊斯坦布尔 SAW伊斯坦布尔/萨比哈
    Asia/Almaty ALA阿拉木图 NQZ阿斯塔纳
    Asia/Tashkent TAS塔什干
    Asia/Ulaanbaatar UBN乌兰巴托
    Europe/London LHR伦敦/希思罗 LGW伦敦/盖特威克 STN伦敦/斯坦斯特德 LTN伦敦/卢顿 MAN曼彻斯特 EDI爱丁堡 BHX伯明翰 GLA格拉斯哥
    Europe/Dublin DUB都柏林
    Europe/Paris CDG巴黎/戴高乐 ORY巴黎/奥利 NCE尼斯 LYS里昂 MRS马赛 TLS图卢兹
    Europe/Berlin FRA法兰克福 MUC慕尼黑 BER柏林 DUS杜塞尔多夫 HAM汉堡 STR斯图加特 CGN科隆
    Europe/Amsterdam AMS阿姆斯特丹
    Europe/Brussels BRU布鲁塞尔
    Europe/Zurich ZRH苏黎世 GVA日内瓦
    Europe/Vienna VIE维也纳
    Europe/Rome FCO罗马 MXP米兰/马尔彭萨 LIN米兰/利纳特 VCE威尼斯 BLQ博洛尼亚 FLR佛罗伦萨 NAP那不勒斯
    Europe/Madrid MAD马德里 BCN巴塞罗那 AGP马拉加
    Europe/Lisbon LIS里斯本 OPO波尔图
    Europe/Athens ATH雅典
    Europe/Copenhagen CPH哥本哈根
    Europe/Stockholm ARN斯德哥尔摩
    Europe/Oslo OSL奥斯陆
    Europe/Helsinki HEL赫尔辛基
    Europe/Warsaw WAW华沙 KRK克拉科夫
    Europe/Prague PRG布拉格
    Europe/Budapest BUD布达佩斯
    Europe/Moscow SVO莫斯科/谢列梅捷沃 DME莫斯科/多莫杰多沃 LED圣彼得堡
    Atlantic/Reykjavik KEF雷克雅未克
    America/New_York JFK纽约/肯尼迪 LGA纽约/拉瓜迪亚 EWR纽约/纽瓦克 BOS波士顿 IAD华盛顿/杜勒斯 DCA华盛顿/里根 BWI巴尔的摩 PHL费城 ATL亚特兰大 MIA迈阿密 MCO奥兰多 CLT夏洛特 RDU罗利 PIT匹兹堡
    America/Detroit DTW底特律
    America/Chicago ORD芝加哥/奥黑尔 MDW芝加哥/中途 IAH休斯敦 DFW达拉斯 AUS奥斯汀 MSP明尼阿波利斯 MSY新奥尔良 STL圣路易斯 BNA纳什维尔
    America/Denver DEN丹佛 SLC盐湖城
    America/Phoenix PHX凤凰城
    America/Los_Angeles LAX洛杉矶 SFO旧金山 SJC圣何塞 SEA西雅图 PDX波特兰 SAN圣迭戈 LAS拉斯维加斯
    Pacific/Honolulu HNL檀香山
    America/Anchorage ANC安克雷奇
    America/Toronto YYZ多伦多 YUL蒙特利尔 YOW渥太华
    America/Vancouver YVR温哥华
    America/Edmonton YYC卡尔加里 YEG埃德蒙顿
    America/Mexico_City MEX墨西哥城
    America/Cancun CUN坎昆
    America/Sao_Paulo GRU圣保罗
    America/Argentina/Buenos_Aires EZE布宜诺斯艾利斯
    America/Lima LIM利马
    America/Bogota BOG波哥大
    America/Panama PTY巴拿马城
    Australia/Sydney SYD悉尼
    Australia/Melbourne MEL墨尔本
    Australia/Brisbane BNE布里斯班 CNS凯恩斯 OOL黄金海岸
    Australia/Perth PER珀斯
    Australia/Adelaide ADL阿德莱德
    Pacific/Auckland AKL奥克兰 CHC基督城 ZQN皇后镇 WLG惠灵顿
    Pacific/Guam GUM关岛 SPN塞班岛
    Pacific/Fiji NAN楠迪
    Africa/Cairo CAI开罗
    Africa/Johannesburg JNB约翰内斯堡 CPT开普敦
    Africa/Nairobi NBO内罗毕
    Africa/Addis_Ababa ADD亚的斯亚贝巴
    Africa/Casablanca CMN卡萨布兰卡
    """
}
