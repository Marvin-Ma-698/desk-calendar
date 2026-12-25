import Foundation

/// 软件自己起的名字，例如“坐飞机去新加坡”“截止：提交报告”。
/// 比较、合并都靠这些字，所以里面一直用中文；给人看和写进日历时，才换成界面的语言。
public enum EventNames {
    /// 后面直接跟着地名的
    private static let trips = [("坐飞机去", "Fly to "), ("坐飞机回", "Fly back to "), ("坐高铁去", "High-speed train to "), ("坐新干线去", "Shinkansen to "), ("坐火车去", "Train to "), ("坐电车去", "Rail to "), ("坐大巴去", "Bus to ")]
    private static let change = (zh: "转机", en: " (transfer)"), stay = (zh: "住", en: "Stay at ")
    /// 可以单独用，也可以后面跟着“：”和名字
    private static let words = [("截止", "Due"), ("上课", "Class"), ("听讲座", "Talk"), ("考试", "Exam"), ("开会", "Meeting"), ("面试", "Interview"), ("入职", "First day"), ("预约", "Appointment"), ("吃饭", "Meal"), ("收快递", "Delivery"), ("取快递", "Pick up parcel"),
                                ("看牙医", "Dentist"), ("看医生", "Doctor"), ("剪头发", "Haircut"), ("看演唱会", "Concert"), ("看电影", "Movie"), ("看展", "Exhibition"), ("看比赛", "Game"), ("看演出", "Show"), ("活动", "Event")]
    private static let whole = [("住酒店", "Stay at a hotel"), ("新日程", "New event")]
    private static let english = Dictionary(uniqueKeysWithValues: words + whole), chinese = Dictionary(uniqueKeysWithValues: (words + whole).map { ($0.1.lowercased(), $0.0) })
    /// 英文名字里“：”前面可能出现的词
    static let tags = Set(words.map(\.1))

    /// 用界面的语言写出来
    public static func shown(_ title: String, _ l: Language = .now) -> String {
        let t = canonical(title)
        guard l == .en else { return t == title || english[t] != nil || trips.contains { t.hasPrefix($0.0) } ? t : title }
        if let x = english[t] { return x }
        for (zh, en) in trips where t.hasPrefix(zh) {
            let p = String(t.dropFirst(zh.count)); if p.isEmpty { return title }
            return p.hasSuffix(change.zh) && p.count > change.zh.count ? en + Places.english(String(p.dropLast(change.zh.count))) + change.en : en + Places.english(p)
        }
        if let (a, b) = split(t, "："), let x = english[a] { return x + ": " + b }
        if isStay(t) { return stay.en + t.dropFirst(stay.zh.count).trimmingCharacters(in: .whitespaces) }
        return title
    }
    /// 换回里面用的中文写法。你自己起的名字原样不动
    public static func canonical(_ title: String) -> String {
        for (zh, en) in trips {
            for (head, tail) in [(zh, change.zh), (en, change.en)] where title.hasPrefix(head) && title.count > head.count {
                let p = String(title.dropFirst(head.count)), through = p.hasSuffix(tail) && p.count > tail.count
                return zh + Places.chinese(through ? String(p.dropLast(tail.count)) : p) + (through ? change.zh : "")
            }
        }
        if let x = chinese[title.lowercased()] { return x }
        if title.hasPrefix(stay.en), title.count > stay.en.count {
            let n = String(title.dropFirst(stay.en.count)); return stay.zh + (n.first!.isASCII ? " " : "") + n
        }
        if let (a, b) = split(title, ":"), tags.contains(a), let x = chinese[a.lowercased()] { return x + "：" + b }
        return title
    }
    /// “住”后面是店名：“住 Example Hotel”“住示例酒店”。“住院”“住宿费”不是
    private static func isStay(_ t: String) -> Bool { t.range(of: "^住(?: +\\S|(?![民所宅院宿处房])\\p{Han}.*(?:酒店|宾馆|饭店|旅馆|民宿|客栈|公寓|旅館|ホテル|宿)$)", options: .regularExpression) != nil }
    private static func split(_ t: String, _ c: Character) -> (String, String)? {
        guard let i = t.firstIndex(of: c) else { return nil }
        let a = t[..<i].trimmingCharacters(in: .whitespaces), b = t[t.index(after: i)...].trimmingCharacters(in: .whitespaces)
        return a.isEmpty || b.isEmpty ? nil : (a, b)
    }
}

/// 地名的中文和英文
public enum Places {
    /// 没有对上的原样不动
    public static func english(_ city: String) -> String { en[city] ?? city }
    static func chinese(_ city: String) -> String { zh[city.lowercased()] ?? city }
    public static func shown(_ city: String) -> String { Language.now == .en ? english(city) : city }

    private static let en = Dictionary(Airport.all.compactMap { a in names[a.code].map { (a.city, $0.city) } } + towns, uniquingKeysWith: { a, _ in a })
    private static let zh = Dictionary(en.map { ($0.value.lowercased(), $0.key) }, uniquingKeysWith: { a, _ in a })
    /// 没有机场、但常坐火车去的地方
    private static let towns = [("京都", "Kyoto"), ("奈良", "Nara"), ("横滨", "Yokohama"), ("镰仓", "Kamakura"), ("箱根", "Hakone"), ("姬路", "Himeji"), ("金泽", "Kanazawa"), ("长野", "Nagano"), ("轻井泽", "Karuizawa"), ("日光", "Nikko"), ("苏州", "Suzhou"), 
                                ("镇江", "Zhenjiang"), ("嘉兴", "Jiaxing"), ("湖州", "Huzhou"), ("绍兴", "Shaoxing"), ("金华", "Jinhua"), ("洛阳", "Luoyang"), ("开封", "Kaifeng"), ("东莞", "Dongguan"), ("佛山", "Foshan"),
                                ("惠州", "Huizhou"), ("秦皇岛", "Qinhuangdao"), ("保定", "Baoding"), ("唐山", "Tangshan")]
    /// 每个机场的英文：“城市/机场名”
    static let names: [String: (city: String, name: String)] = Dictionary(uniqueKeysWithValues: table.split(whereSeparator: { ",\n".contains($0) }).map { s in
        let x = s.trimmingCharacters(in: .whitespaces), p = x.dropFirst(4).split(separator: "/")
        return (String(x.prefix(3)), (String(p[0]), p.count > 1 ? String(p[1]) : ""))
    })
    private static let table = """
    PEK Beijing/Capital, PKX Beijing/Daxing, PVG Shanghai/Pudong, SHA Shanghai/Hongqiao, CAN Guangzhou/Baiyun, SZX Shenzhen/Bao'an, TFU Chengdu/Tianfu, CTU Chengdu/Shuangliu, CKG Chongqing/Jiangbei, HGH Hangzhou/Xiaoshan, XIY Xi'an/Xianyang
    KMG Kunming/Changshui, NKG Nanjing/Lukou, WUH Wuhan/Tianhe, CSX Changsha/Huanghua, XMN Xiamen/Gaoqi, TAO Qingdao/Jiaodong, TSN Tianjin/Binhai, CGO Zhengzhou/Xinzheng, HAK Haikou/Meilan, SYX Sanya/Phoenix, URC Urumqi, HRB Harbin/Taiping
    SHE Shenyang/Taoxian, DLC Dalian/Zhoushuizi, JJN Quanzhou/Jinjiang, FOC Fuzhou/Changle, NNG Nanning/Wuxu, KWE Guiyang/Longdongbao, KWL Guilin/Liangjiang, LHW Lanzhou/Zhongchuan, TYN Taiyuan/Wusu, CGQ Changchun/Longjia, HET Hohhot/Baita
    INC Yinchuan/Hedong, XNN Xining/Caojiapu, LXA Lhasa/Gonggar, SJW Shijiazhuang/Zhengding, TNA Jinan/Yaoqiang, HFE Hefei/Xinqiao, KHN Nanchang/Changbei, NGB Ningbo/Lishe, WNZ Wenzhou/Longwan, WUX Wuxi/Shuofang
    CZX Changzhou/Benniu, YNT Yantai/Penglai, WEH Weihai/Dashuibo, ZUH Zhuhai/Jinwan, SWA Shantou/Chaoshan, LJG Lijiang/Sanyi, DLU Dali, JHG Xishuangbanna/Gasa, MIG Mianyang/Nanjiao, YIW Yiwu, NTG Nantong/Xingdong, YTY Yangzhou/Taizhou, XUZ Xuzhou/Guanyin
    LYG Lianyungang/Huaguoshan, YNJ Yanji/Chaoyangchuan, DYG Zhangjiajie/Hehua, ZHA Zhanjiang/Wuchuan, BHY Beihai/Fucheng, YIH Yichang/Sanxia, XFN Xiangyang/Liuji, LYI Linyi/Qiyang, JNG Jining, WUA Wuhai, BAV Baotou/Donghe, HLD Hailar, JXA Jixi, MDG Mudanjiang
    JMU Jiamusi, HIA Huai'an/Lianshui, YNZ Yancheng/Nanyang, HSN Zhoushan/Putuoshan, TXN Huangshan/Tunxi, JZH Jiuzhaigou/Huanglong, KHG Kashgar, KRL Korla, YIN Yining, AKU Aksu, DNH Dunhuang
    HND Tokyo/Haneda, NRT Tokyo/Narita, KIX Osaka/Kansai, ITM Osaka/Itami, UKB Kobe, NGO Nagoya/Chubu, CTS Sapporo/New Chitose, FUK Fukuoka, OKA Okinawa/Naha, KOJ Kagoshima, HIJ Hiroshima, SDJ Sendai, KMQ Komatsu, TOY Toyama, TAK Takamatsu
    MYJ Matsuyama, KCZ Kochi, TKS Tokushima, OKJ Okayama, KMJ Kumamoto, OIT Oita, KMI Miyazaki, NGS Nagasaki, HSG Saga, KKJ Kitakyushu, HKD Hakodate, AKJ Asahikawa, KUH Kushiro, OBO Obihiro, MMB Memanbetsu, AOJ Aomori, AXT Akita, GAJ Yamagata
    FKS Fukushima, KIJ Niigata, IBR Ibaraki, FSZ Shizuoka, YGJ Yonago, TTJ Tottori, IZO Izumo, UBJ Yamaguchi/Ube, ISG Ishigaki, MMY Miyakojima, SHM Nanki/Shirahama, TSJ Tsushima, ASJ Amami
    ICN Seoul/Incheon, GMP Seoul/Gimpo, PUS Busan/Gimhae, CJU Jeju, TAE Daegu, CJJ Cheongju, TPE Taipei/Taoyuan, TSA Taipei/Songshan, KHH Kaohsiung, RMQ Taichung, TNN Tainan, HUN Hualien, HKG Hong Kong, MFM Macau, SIN Singapore/Changi
    BKK Bangkok/Suvarnabhumi, DMK Bangkok/Don Mueang, HKT Phuket, CNX Chiang Mai, KBV Krabi, USM Koh Samui, HDY Hat Yai, CEI Chiang Rai, UTP Pattaya, KUL Kuala Lumpur, PEN Penang, LGK Langkawi, JHB Johor Bahru, BKI Kota Kinabalu, KCH Kuching
    SGN Ho Chi Minh City, HAN Hanoi, DAD Da Nang, CXR Nha Trang, PQC Phu Quoc, MNL Manila, CEB Cebu, CRK Clark, MPH Boracay, CGK Jakarta, DPS Bali, PNH Phnom Penh, SAI Siem Reap, VTE Vientiane, LPQ Luang Prabang, RGN Yangon, BWN Brunei
    DEL New Delhi, BOM Mumbai, BLR Bengaluru, MAA Chennai, HYD Hyderabad, CCU Kolkata, CMB Colombo, KTM Kathmandu, MLE Malé, DAC Dhaka, ISB Islamabad, KHI Karachi, LHE Lahore, DXB Dubai, AUH Abu Dhabi, DOH Doha, RUH Riyadh, JED Jeddah, TLV Tel Aviv
    IST Istanbul, SAW Istanbul/Sabiha Gökçen, ALA Almaty, NQZ Astana, TAS Tashkent, UBN Ulaanbaatar, LHR London/Heathrow, LGW London/Gatwick, STN London/Stansted, LTN London/Luton, MAN Manchester, EDI Edinburgh, BHX Birmingham, GLA Glasgow
    DUB Dublin, CDG Paris/Charles de Gaulle, ORY Paris/Orly, NCE Nice, LYS Lyon, MRS Marseille, TLS Toulouse, FRA Frankfurt, MUC Munich, BER Berlin, DUS Düsseldorf, HAM Hamburg, STR Stuttgart, CGN Cologne, AMS Amsterdam, BRU Brussels, ZRH Zurich
    GVA Geneva, VIE Vienna, FCO Rome, MXP Milan/Malpensa, LIN Milan/Linate, VCE Venice, BLQ Bologna, FLR Florence, NAP Naples, MAD Madrid, BCN Barcelona, AGP Málaga, LIS Lisbon, OPO Porto, ATH Athens, CPH Copenhagen, ARN Stockholm, OSL Oslo
    HEL Helsinki, WAW Warsaw, KRK Krakow, PRG Prague, BUD Budapest, SVO Moscow/Sheremetyevo, DME Moscow/Domodedovo, LED Saint Petersburg, KEF Reykjavik, JFK New York/JFK, LGA New York/LaGuardia, EWR New York/Newark, BOS Boston
    IAD Washington/Dulles, DCA Washington/Reagan, BWI Baltimore, PHL Philadelphia, ATL Atlanta, MIA Miami, MCO Orlando, CLT Charlotte, RDU Raleigh, PIT Pittsburgh, DTW Detroit, ORD Chicago/O'Hare, MDW Chicago/Midway, IAH Houston, DFW Dallas
    AUS Austin, MSP Minneapolis, MSY New Orleans, STL St. Louis, BNA Nashville, DEN Denver, SLC Salt Lake City, PHX Phoenix, LAX Los Angeles, SFO San Francisco, SJC San Jose, SEA Seattle, PDX Portland, SAN San Diego, LAS Las Vegas, HNL Honolulu
    ANC Anchorage, YYZ Toronto, YUL Montreal, YOW Ottawa, YVR Vancouver, YYC Calgary, YEG Edmonton, MEX Mexico City, CUN Cancún, GRU São Paulo, EZE Buenos Aires, LIM Lima, BOG Bogotá, PTY Panama City, SYD Sydney, MEL Melbourne, BNE Brisbane
    CNS Cairns, OOL Gold Coast, PER Perth, ADL Adelaide, AKL Auckland, CHC Christchurch, ZQN Queenstown, WLG Wellington, GUM Guam, SPN Saipan, NAN Nadi, CAI Cairo, JNB Johannesburg, CPT Cape Town, NBO Nairobi, ADD Addis Ababa, CMN Casablanca
    """
}
