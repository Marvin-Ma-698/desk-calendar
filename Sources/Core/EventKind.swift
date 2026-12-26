import Foundation

/// 按标题给日程分类。同一类在日历上用同一个颜色，图标分得更细，不用看字也能认出来。
/// 办事、家务这些有图标，颜色用日历自己的；分不出类的也用日历自己的颜色，没有图标。
public struct EventKind: Equatable, Sendable {
    /// 出行、截止、上课、要上台或应考、见人、生活、看病、其他
    public enum Tone: String, CaseIterable, Sendable { case travel, due, study, stage, meet, life, health, plain }
    public let tone: Tone
    /// SF Symbols 里的名字，或者 hospital
    public let icon: String?
    /// 系统里没有医院的图标，界面上自己画
    public static let hospital = "hospital"

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    /// words 是中文和日文；english 要是整个词，前后可以紧挨着汉字
    private static func row(_ icon: String, _ tone: Tone, _ words: String, _ english: String) -> (NSRegularExpression, Tone, String) {
        (re([words, "(?<![a-z])(?:\(english))(?![a-z])"].filter { !$0.isEmpty }.joined(separator: "|")), tone, icon)
    }
    /// 从上往下，先对上的算。说得越具体的越靠前：“宠物医院”在“医院”前面，“预约”在最后
    private static let rules: [(NSRegularExpression, Tone, String)] = [
        row("flag.fill", .due, #"截止|期限|締め?切|〆切|必着|提交|提出|投稿|(?<![外社成])交(?![大通流接友])[^，。 ]{0,4}(?:论文|作业|稿|报告|材料|卷|申请表|PPT)|(?:论文|作业|稿|报告|材料).{0,2}要交"#, #"deadline|ddl|due|submit|submission|hand(?:ing)? in|turn in"#),

        // 看病
        row("pawprint.fill", .health, #"(?:宠物|动物|動物|ペット)(?:医院|病院|诊所|クリニック)|兽医|獣医|(?:猫|狗|犬|宠物|ペット).{0,4}(?:看病|打针|疫苗|体检|绝育|ワクチン|病院|[健検]診|健康診断)|绝育|去勢"#, #"vets?|veterinar(?:y|ian)|neuter(?:ing)?|spay(?:ing)?"#),
        row("drop.fill", .health, #"[献捐]血|血液センター"#, #"(?:donate|donating|give|giving) blood|blood (?:donation|drive)|platelets|plasma donation"#),
        row("syringe.fill", .health, #"疫苗|接[种種]|ワクチン|打.{0,4}针|注射|[抽验查採采]血|血常规|血液検査"#, #"vaccin\w*|flu shots?|boosters?|booster shot|jabs?|injections?|shots|blood (?:tests?|work|draw)"#),
        row("pills.fill", .health, #"[吃服买取拿开配领换喂抓].{0,3}药(?!学|理)|药[店房]|薬局|お薬|薬を|薬も|服薬|[处処]方"#, #"pharmacy|prescriptions?|medicines?|medication|meds|pills?|drugstore|refills?|inhaler"#),
        row("eyeglasses", .health, #"眼镜|眼鏡|メガネ|めがね|验光|配镜|视力|視力|隐形|コンタクト|镜框|镜片"#, #"glasses|eye ?(?:exams?|tests?)|optician|optometrist|contact lens(?:es)?"#),
        row(hospital, .health, #"医院|病院|医生|大夫|医者|诊所|診所|診療|クリニック|看病|[就门急看问初复複]诊|[再初受来問]診|診察|挂号(?!信)|通院|[住出入退]院(?![生試试线])|手[术術]|[体健]检|[健検]診|健康診断|人間ドック|[BＢ]超|彩超|エコー検査|胃カメラ|内視鏡|[胃肠]镜|核磁共振|核酸(?![提电序合])|化验|CT[检検]|レントゲン|[精再]密?検査|产检|复查(?![代数论稿文])|(?:身体|全身|做|去)检查|"#
            + #"输液|吊水|点滴|化疗|放疗|人工透析|骨折|拆线|抜糸|[内外眼骨儿妇产牙歯]科(?![技学研目普协])|(?:皮肤|皮膚|口腔|耳鼻喉?|咽喉|小児|婦人|泌尿器?|神经|神経|精神|整形|肛肠|消化器?|循環器|呼吸器?)科|看牙|[拔补洗种镶矫整磨]牙|牙[医齿疼痛套周]|智齿|正畸|矫正|矯正|根管|抜歯|歯医者|歯列|虫歯|親知らず|歯の|歯石|ホワイトニング|"#
            + #"中医(?![课学药讲理])|针灸|鍼|推拿|拔罐|刮痧|正骨|[接整]骨|整体院|^整体$|理[疗療]|康复|复健|リハビリ|心理(?:咨询|医生|治疗|门诊)|(?<!キャリア)カウンセリング|探病|見舞い|病假|発熱外来|甲状腺|结节|湿疹|过敏|痔疮|看(?:感冒|发烧|嗓子|皮肤|眼睛|耳朵|鼻子|腰|膝盖|胃)"#,
            #"doctors?|physicians?|gp|dentists?|dental|orthodont\w*|clinics?|hospitals?|surger(?:y|ies)|physio(?:therapy|therapist)?|physical(?: therapy| exam|$)|check-?ups?|(?:medical|health) (?:exams?|checks?|screening)|dermatolog\w*|gynecolog\w*|pediatric\w*|cardiolog\w*|psychiatr\w*|psychologist|^therapy|therapist|(?<!career )counsell?ing|x-?rays?|mri|ct scan|ultrasound|colonoscopy|endoscopy|teeth|tooth|root canal|braces|acupuncture|chiropract\w*|urgent care|get (?:my |the )?[a-z]+ checked|sick (?:leave|day)|covid"#),

        // 出行
        row("bed.double.fill", .travel, #"^住(?![民所宅院])|酒店|宾馆|客栈|青旅|ホテル|旅館|旅馆|民宿|入住|退房|[宿前後外]泊|泊まり|チェック(?:イン|アウト)"#, #"hotels?|^stay at|hostel|airbnb|motel|check(?:ing)?[- ]?(?:in|out)"#),
        row("airplane", .travel, #"飞机(?!模型)|飛行機|航班|フライト|机场|空港|^飞(?![书盘镖])|[起直]飞|[接送登转]机(?![构会器])|搭乗|机票|航空券|值机"#, #"flights?|^fly (?:back )?to|airport|boarding|layover|plane|terminal [0-9]"#),
        row("tram.fill", .travel, #"高铁|火车|动车|列车|新幹線|新干线|電車|电车|特急|地铁|地下鉄|轻轨|城际|夜行列車|[车車]票|切符|乗車|JR(?![a-z])"#, #"trains?(?! (?:the|a|an|my|new) )|^rail to|shinkansen|metro|subway|railway"#),
        row("bus.fill", .travel, #"大巴|巴士|公交|班车|校车|(?<!シラ|キャン|カン|ミニ)バス(?![ケタルロトク])"#, #"bus|buses|shuttle"#),
        row("ferry.fill", .travel, #"轮渡|渡轮|[坐乘]船|游轮|邮轮|游船|船票|フェリー|クルーズ|遊覧船|高速船|摆渡|乗船|出港|船の"#, #"ferry|cruise|boat (?:trip|tour|ride)"#),
        row("car.fill", .travel, #"自驾|开车|驾车|租车|[打拼叫约包]车|打的(?=去|到|回|士|$)|顺风车|出租车|网约车|レンタカー|カーシェア|(?<!google)(?<!google )ドライブ|タクシー"#, #"taxi|cab|uber|lyft|road ?trip|car (?:rental|hire)|rental car|(?:rent|hire) a car|carpool|drive to"#),
        row("suitcase.fill", .travel, #"旅行|旅游|出差|出張|回国|帰国|回家|老家|返乡|帰省|里帰り|実家|探亲|行李|荷造り|パッキング|出国|度假|^出[发発]|旅の|旅支度"#, #"trips?|travel(?:l?ing)?|pack(?:ing)?|vacation|getaway|luggage|suitcase"#),

        // 要上台或应考的，和找工作
        row("briefcase.fill", .meet, #"招聘会|宣讲会|双选会|校招|秋招|春招|求职|找工作|内推|就活|就職活動|合同説明会|合説|(?:会社|企業|公司|企业|採用).{0,6}[説说]明|インターン|实习(?![课报])|O[BG]訪問|キャリア(?:相談|センター|フェア|カウンセリング)|転職"#, #"(?:job|career) (?:fair|hunt(?:ing)?|expo|cent(?:er|re)|counsell?ing)|info(?:rmation)? session|internship|recruit(?:ing|ment|er)|networking (?:event|drinks|night|lunch|dinner|session)"#),
        row("briefcase.fill", .stage, #"面试|面接|(?<!三者|護者|個人|園の|校の)面談|[二三终群]面$|内定(?!式)|最終選考"#, #"interviews?"#),
        row("mic.fill", .stage, #"开题报告|[期年][末中终]汇报"#, #"final presentation"#),
        row("graduationcap.fill", .stage, #"考[试試查査]|試験(?![管片薬])|期[末中](?![聚休])|[答口][辩試试]|[审審][查査]会|公聴会|笔试|[复初入][试試]|测验|(?:在线|性格|职业)测评|模拟?考|模試|小测|テスト(?![ラ環運機版]|を書)|検定|適性検査|[高中国省公法]考(?![虑察古])|考研|[统联补重路]考(?![虑察古])|科目[一二三四]|四六级|雅思|托福|托业|毕业(?![论照旅设])|卒業(?![論旅写制研])|学位[授記服]|修了式|结业"#,
            #"exams?|quiz(?:zes)?|midterms?|finals|tests?(?! (?:drive|run|the|new|flight|build))|defen[cs]e|viva|toefl|ielts|toeic|jlpt|gre|gmat|graduation|commencement|cap and gown"#),
        row("mic.fill", .stage, #"汇报|开场白|讲稿|(?<!合格|結果|当選)発表|发表|演[讲講]|致辞|スピーチ|プレゼン(?!ト)|路演|开题|[做作]报告|口头报告|(?<!听|听场|听个)学术报告|報告会|报告会|主持|登壇|デモ(?![ング])"#, #"presentations?|presenting|^present(?! (?:for|from|shopping|ideas?))(?= )|speech|keynote|pitch(?! (?:the|a|our) )|demos?|poster session"#),
        row("backpack.fill", .study, #"开学|返校|新学期|入学(?![試试])|始業式|終業式|新生报到|オリエンテーション"#, #"back to school|first day of (?:school|class(?:es)?)|orientation|new semester"#),
        row("building.2.fill", .stage, #"入职(?!培训)|入職|(?<!加)入社(?![团区会交])|报到|到岗|转正|内定式|[试試]用期"#, #"first day|onboarding|new job"#),

        // 吃喝玩乐
        row("frying.pan.fill", .life, #"做(?:饭|菜|蛋糕|甜[点品]|面包|便当|早餐|午饭|晚饭|晚餐|.{0,4}[肉鱼汤饼]|.{0,3}(?:提拉米苏|布丁|曲奇|披萨|寿司|蛋挞|泡芙))|下厨|[烧炒炖]菜|煲汤|包(?:饺子|粽子|馄饨)|烘焙|烤(?:蛋糕|面包|饼干)|备餐|自炊|料理(?:教室|を作|作り)|作り置き|(?:弁当|菓子|パン|ケーキ|クッキー|餃子|夕飯|ご飯|ごはん|汁|カレー|スープ|パスタ).?(?:作|焼)"#, #"cook(?:ing)?|bak(?:e|ing)|meal prep|make (?:pasta|pizza|dinner|lunch|bread|soup|curry|dumplings|pancakes)"#),
        row("gift.fill", .life, #"礼物|[送挑选]礼|伴手礼|プレゼント|贈り物|お土産|红包|お年玉"#, #"gifts?|presents|(?:a|the|birthday) present|secret santa"#),
        row("birthday.cake.fill", .life, #"生日|誕生日|誕生[会祭]|周岁|满月酒|百日宴|蛋糕|ケーキ|バースデー|[过祝大]寿(?!司)|寿宴|還暦"#, #"birthday|b-?day|cake"#),
        row("heart.fill", .life, #"约会(?!议)|相亲|(?:结婚|恋爱|交往|在一起|結婚|付き合).{0,4}[纪記]念日|^[纪記]念日$|情人节|七夕|バレンタイン|ホワイトデー|(?<!アップ)デート(?!ブック)|婚[礼宴纱]|[结订求]婚|結婚|领证|披露宴|喜酒|[表告]白|见家长|プロポーズ"#, #"^dates?|date night|(?:wedding |our )?anniversary|weddings?|valentine['’]?s?|engagement (?:party|dinner|photos?)|bridal|bridesmaid"#),
        row("party.popper.fill", .life, #"派对|聚会|聚聚|小聚|轰趴|联欢|团建|同[学窓窗]会|[歓欢][迎送]会|送[別别]会|忘年会|新年会|打ち上げ|懇親会|女子会|迎新|跨年|年越し(?!そば)|カウントダウン|庆祝|お祝い|パーティ|谢师宴"#, #"(?<!third |third-)part(?:y|ies)|reunion|get-?togethers?|celebrat\w*|new year['’]?s? eve|countdown|farewell|housewarming|baby shower|potluck"#),
        row("fork.knife", .life, #"[早午晚][饭餐]|中餐|[吃约]饭|吃(?![药惊亏力醋苦完透])|聚餐|请客|火锅|烧烤|撸串|烤[肉鱼串]|拉面|ラーメン|寿司|焼肉|鍋|自助餐|早茶|夜宵|宵夜|年夜饭|团圆饭|外卖|订餐|餐厅|饭局|レストラン|[朝昼夕晩夜]ご?[飯食]|[朝昼夕晩]ごはん|ご飯|ごはん|会食|食事|食べ|ランチ|ディナー|バイキング|ビュッフェ|うどん|そば(?![にでの])|お好み焼き"#, #"dinners?|lunch(?:es)?|brunch|breakfast|supper|bbq|barbecue|restaurant|buffet|eat(?:ing)?|^meal|ramen|sushi|pizza|hot ?pot|dim sum|food(?! ?bank)"#),
        row("wineglass.fill", .life, #"喝.{0,3}酒|酒吧|清吧|小酌|喝一杯|品酒|红酒|啤酒|居酒屋|飲み(?![物薬込])|二次会|ビアガーデン|ビール|ワイン|日本酒|威士忌|ウイスキー|[白黄清]酒|香槟|[干乾]杯"#, #"drinks|bar(?! (?:chart|graph))|pub|beers?|wine|happy hour|cocktails?|brewery|whiske?y"#),
        row("cup.and.saucer.fill", .life, #"咖啡|奶茶|[喝饮品].{0,2}茶|下午茶|茶[会话馆]|カフェ(?![イテ])|お茶(?!の水)|コーヒー|喫茶|抹茶|(?<!カ)ラテ(?![ンラッ])|星巴克|スタバ"#, #"coffee|caf[eé]s?|tea|boba|espresso|latte|matcha"#),
        row("gift.fill", .life, #"圣诞|クリスマス|平安夜"#, #"christmas|xmas"#),
        row("popcorn.fill", .life, #"电影|影[院城]|映画|シネマ|观影|首映|試写会"#, #"movies?|films?|cinema|premiere"#),
        row("photo.artframe", .life, #"看展|展[览覧]|展示会|[^发开进扩拓伸施]展$|美[术術]馆|美術館|博物[馆館]|科技馆|科学館|画廊|ギャラリー|个展|個展|[漫车画书]展"#, #"exhibitions?|museums?|gallery|expo|biennale|art show"#),
        row("theatermasks.fill", .life, #"话剧|[音歌舞]乐?剧|舞台|戏[剧曲]|京剧|昆曲|看戏|相声|脱口秀|漫才|落語|歌舞伎|宝塚|演出|公演|马戏|ミュージカル|お笑い|[剧劇][场場院团]|観劇|芝居|演劇"#, #"theat(?:er|re)|musicals?|opera|plays|comedy|circus|show"#),
        row("music.mic", .life, #"唱(?:歌|K)|K歌|KTV|カラオケ|演唱会|音[乐楽][节祭]|ライブ(?![ラ配中カ])|フェス(?!ティ)|ワンマン|追星|看live"#, #"karaoke|concerts?|gigs?|live music|music festival"#),
        row("music.note", .life, #"练琴|[弹学]琴|钢琴|ピアノ|吉他|ギター|小提琴|大提琴|バイオリン|架子鼓|打鼓|ドラム|古筝|声乐|乐器|楽器|乐[队团]|バンド|合唱|合奏|吹奏楽|排练|彩排|リハーサル|音[乐楽]会|コンサート|交响|オーケストラ|音乐课|练声|発声|作曲"#, #"piano|guitar|violin|cello|drums?|bands?|choir|orchestra|rehearsal|recital|symphony|jam session|music lessons?"#),
        row("dice.fill", .life, #"桌游|剧本杀|密室|狼人杀|麻将|麻雀|棋|将棋|囲碁|扑克|打牌|ボードゲーム|人狼|脱出ゲーム"#, #"board games?|escape room|mahjong|poker|chess|card games?"#),
        row("gamecontroller.fill", .life, #"游戏|ゲーム(?!セ)|电竞|开黑|上分|副本"#, #"gaming|video games?|esports|game night|raid night|xbox|playstation|nintendo"#),
        row("camera.fill", .life, #"拍照|摄影|拍摄|证件照|毕业照|修图|写真|撮影|约拍|照相"#, #"photo(?:s|shoot| shoot|graphy)?|headshots?|portrait (?:session|shoot|photos?)"#),
        row("tent.fill", .life, #"露营|野营|帐篷|テント|キャンプ|グランピング|[夏冬]令营|合宿|篝火|焚き?火"#, #"camp(?:ing)?|glamping|tents?|campfire|bonfire"#),
        row("fireworks", .life, #"烟花|花火|灯会|灯光[秀节]|イルミネーション"#, #"fireworks|light show|illuminations?"#),
        row("pawprint.fill", .life, #"[动動]物[园園]|水族[馆館]|海洋[馆公]|サファリ|牧[場场]|看(?:猴子|熊猫|大象)|パンダ"#, #"zoo|aquarium|safari|farm"#),
        row("ticket.fill", .life, #"门票|抢票|チケット|游乐[园场]|遊園地|迪士尼|ディズニー|环球影城|欢乐谷|庙会|灯节|过山车|摩天轮|観覧車|ジェットコースター|(?<!感謝|前夜)祭り?$|お祭り|[学大文]化?園?祭|テーマパーク"#, #"tickets?|disney(?:land|sea|world)?|(?:theme|amusement|water) park|festival|carnival|fun ?fair"#),
        row("wind", .life, #"跳伞|スカイダイビング|蹦极|バンジー|滑翔伞|パラグライダー"#, #"skydiv(?:e|ing)|bungee(?: jump(?:ing)?)?|paraglid(?:e|ing)"#),
        row("sailboat.fill", .life, #"划船|皮划艇|帆船|カヤック|カヌー|ヨット"#, #"kayak(?:ing)?|canoe(?:ing)?|sailing|rowing"#),
        row("sun.horizon.fill", .life, #"[看拍等山海边]日[出落]|(?<![0-9０-９])日の出(?![勤張社席荷発])|[看拍]夕阳|夕陽"#, #"sunrise|sunset"#),
        row("moon.stars.fill", .life, #"流星|[观看]星(?![期巴级])|星空|赏月|お月見|^月見(?!バ|積)|天体観測|看[日月]食|[日月][全环偏]食|皆既"#, #"stargazing|meteor shower|eclipse"#),
        row("beach.umbrella.fill", .life, #"海边|海滩|沙滩|看海(?!洋)|赶海|潜水|浮潜|冲浪|海水浴|ビーチ|ダイビング|シュノーケ|サーフィン|海に|砂浜|浜辺"#, #"beach|snorkel(?:l?ing)?|surf(?:ing)?|diving|scuba|sandcastle"#),
        row("bathtub.fill", .life, #"温泉|泡汤|銭湯|サウナ|桑拿|汗蒸|泡澡|岩盤浴|足湯|泡脚"#, #"onsen|sauna|hot springs?"#),
        // 运动
        row("dumbbell.fill", .life, #"健身|撸铁|举铁|力量训练|练力量|私教|练[腿背胸臀]|ジム|筋トレ|跳操|体幹|スクワット"#, #"gym|workout|weights|weightlifting|crossfit|personal train(?:er|ing)|leg day|squats?|hiit"#),
        row("figure.pool.swim", .life, #"游泳|泳池|水泳|プール|スイミング|[蛙仰蝶]泳|自由泳|クロール|平泳ぎ"#, #"swim(?:ming)?|pool"#),
        row("figure.skiing.downhill", .life, #"滑雪|雪场|スキー|スノボ|スノーボード|单板|双板|ゲレンデ"#, #"ski(?:ing)?|snowboard(?:ing)?"#),
        row("snowflake", .life, #"滑冰|溜冰|スケート(?!ボ)"#, #"(?:ice |roller )?skat(?:e|ing)"#),
        row("figure.climbing", .life, #"攀岩|抱石|ボルダリング|クライミング"#, #"climb(?:ing)?|bouldering"#),
        row("figure.hiking", .life, #"爬山|登山|徒步|ハイキング|トレッキング|山登り"#, #"hik(?:e|es|ing)|trek(?:king)?"#),
        row("basketball.fill", .life, #"篮球|バスケ|ミニバス"#, #"basketball"#),
        row("soccerball", .life, #"足球|踢球|サッカー|フットサル"#, #"soccer|football|futsal"#),
        row("tennis.racket", .life, #"网球|テニス"#, #"tennis"#),
        row("figure.badminton", .life, #"羽毛?球|バドミントン|バトミントン"#, #"badminton"#),
        row("figure.table.tennis", .life, #"乒乓|卓球"#, #"ping[- ]?pong"#),
        row("volleyball.fill", .life, #"排球|バレーボール"#, #"volleyball"#),
        row("baseball.fill", .life, #"棒球|垒球|野球|キャッチボール"#, #"baseball|softball"#),
        row("figure.golf", .life, #"高尔夫|ゴルフ"#, #"golf(?:ing)?"#),
        row("figure.bowling", .life, #"保龄球|ボウリング"#, #"bowling"#),
        row("figure.martial.arts", .life, #"拳击|跆拳道|柔道|剑道|剣道|空手|武术|太极|格闘|ボクシング|カラテ"#, #"boxing|karate|judo|taekwondo|kendo|martial arts|tai chi"#),
        row("bicycle", .life, #"骑行|骑(?!.{0,2}摩).{0,3}车|单车|山地车|自行车|サイクリング|自転車|ロードバイク|クロスバイク"#, #"cycling|bik(?:e|ing)|bicycle"#),
        row("figure.dance", .life, #"跳舞|舞蹈|街舞|练舞|芭蕾|广场舞|ダンス|バレエ|ヒップホップ"#, #"danc(?:e|ing)|ballet|zumba"#),
        row("figure.mind.and.body", .life, #"瑜[伽珈]|普拉提|冥想|打坐|ヨガ|ピラティス|瞑想|按摩|足疗|マッサージ|拉伸|ストレッチ"#, #"yoga|pilates|meditat(?:e|ion)|massage|spa|stretch(?:ing)?|reflexology"#),
        row("figure.run", .life, #"跑步|[晨夜慢长快]跑|跑.{0,3}公里|马拉松|マラソン|ランニング|ジョギング|ラン$|运动(?![鞋服衣裤])|打球|约球|锻炼|運動|スポーツ"#, #"^run|running|(?:morning|evening|trail|fun|5k|10k) run|jog(?:ging)?|marathon|sports?|exercise|interval (?:training|sprints?|runs?)"#),
        row("trophy.fill", .life, #"比赛|[球观]赛|[决初复]赛|锦标赛|联赛|世界杯|奥运|[运運][动動]会|試合|竞赛|コンテスト|コンペ|観戦|颁奖|看球|参赛|出場"#, #"match(?:es)?|tournament|league|championships?|world cup|olympics|contest|competition|^game|(?:ball|basketball|baseball|football|soccer) game"#),
        row("fish.fill", .life, #"[钓釣]鱼?り?(?!銭)"#, #"fishing"#),
        row("paintpalette.fill", .life, #"画画|绘画|絵画|素描|水彩|油画|スケッチ|お絵かき|書道|书法|手工|陶[艺芸]|編み物|刺[绣繍]|手芸"#, #"paint(?:ing)?|water ?colou?rs?|drawing|sketch(?:ing)?|pottery|crafts?|calligraphy|knitting"#),
        row("tv.fill", .life, #"[追看刷]剧|看番|追番|综艺|看电视|动漫|アニメ|ドラマ|テレビ|纪录片|ドキュメンタリー"#, #"tv|anime|netflix|series|season finale|documentary|finale"#),

        // 上课和自己学。上课在做实验前面：“細胞工学 第3回”是课
        row("book.fill", .study, #"文献|(?:读|看|讲)(?:paper|论文)|论文阅读|ジャーナルクラブ|論文を?読|抄読会|[读看]综述"#, #"journal club|paper reading|read(?:ing)? papers?|literature review|peer review"#),
        row("book.closed.fill", .study, #"上课|课程|课$|第 ?[0-9０-９一二三四五六七八九十]+ ?[回讲课]|講義|授業(?!料)|特論|演習|ゼミ|セミナー|讲座|講座|講演|レクチャー|培训|研修|講習|研讨会|听课|网课|公开课|补课|家教|选课|抢课|輪[講読]|補講|塾|听.{0,6}报告|英会話"#, #"class(?:es)?|lectures?|seminars?|webinar|workshops?|courses?|lessons?|tutorial|tutoring|^talk(?=$|:)|training"#),
        row("flask.fill", .study, #"实验(?!室.*会)|実験(?!室.*会)|显微镜|顕微鏡|共[聚焦]焦?|测序|电泳|電気泳動|跑胶|细胞|細胞|传代|継代|培[养養]|转染|质粒|离心|样品|サンプル|测样|制样|核磁|质谱|试剂|試薬|小鼠|測定|测定|养菌|仪器"#, #"experiments?|lab(?! ?meeting)|q?pcr|nmr|western blot|microscop(?:e|y)|cell culture|sequencing|assay|mass spec(?:trometry)?"#),
        row("chart.bar.fill", .study, #"数据|データ(?:分析|整理|解析)|[统統][计計]|集計|图表|[作画]图|建模|仿真|シミュレーション|解析|可视化|做表格"#, #"data ?(?:analysis|entry|cleaning|sets?)|analy[sz]e|simulation|statistics|pivot tables?|excel|spreadsheet"#),
        row("laptopcomputer", .plain, #"代码|编程|テストを書|调试|上线|发版|コード(?!ネ|レ)|部署|联调|修bug|プログラミング|コーディング|デプロイ|リリース|実装"#, #"cod(?:e|ing)(?!name)|bugs?|programming|debug(?:ging)?|deploy(?:ment)?|release|launch|hackathon|refactor|pull requests?|unit tests?"#),
        row("pencil.line", .study, #"写(?![真生字信]|邮件|明信片|简历|写)|改(?:论文|稿|简历|报告|PPT)|修改|润色|论文|[卒修]論|論文|レポート|執筆|原稿|作业|宿題|课题|課題|[做刷]题|PPT|スライド|[周日月]报|週報|日報|作文|综述|设计|設計|デザイン|[做改画].{0,2}海报|ポスター(?:作|を作)"#, #"design|writ(?:e|ing)|essay|homework|thesis|dissertation|draft|paper|assignments?|slides?|report"#),
        row("books.vertical.fill", .study, #"自习|[复预]习|温书|背(?:单词|书|诵|课文)|学习|学(?:日语|英语|外语|法语|德语)|备考|勉強(?!会)|自習|予習|復習|图书馆|図書館|[还借]书|単語|练(?:字|听力|口语)|(?:[日英法德韩俄泰外]|西班牙|葡萄牙|意大利|阿拉伯)语(?!音)"#, #"stud(?:y|ying)|revision|revise|library|vocab(?:ulary)?|flashcards"#),
        row("book.fill", .life, #"[读看].{0,3}(?:书|小说|绘本)|読書|阅读|漫[画畫]|書店|书店|本屋|を読む"#, #"reading|book ?club|bookstore|^read"#),

        // 见人
        row("figure.and.child.holdinghands", .plain, #"[接送带陪].{0,3}(?:孩子|娃|宝宝|女儿|儿子|小孩|小朋友)|孩子|幼[儿稚][园園]|保育園|家长会|亲子|三者面談|保護者|参観|子ども|子供|学童|[園校]の(?:面談|懇談|行事)|懇談会"#, #"kids?|school (?:run|drop[- ]?off|pick[- ]?up)|daycare|kindergarten|babysit(?:ting)?|playdate|parents['’]? evening|parent[- ]teacher|pta|nursery"#),
        row("leaf.fill", .plain, #"墓|祭祖|上坟|葬|追悼|告别[式会]|法事|法要|通夜|浇[花水]|水やり|[买种]花|花[束店屋]|盆栽|园艺|绿植|种菜|多肉|换盆|施肥|除草|ガーデニング|庭仕事|草むしり|植え|清明|祭扫|納骨|お彼岸"#, #"funeral|memorial service|grave|water(?:ing)? (?:the |my )?(?:plants?|flowers|garden)|garden(?:ing)?|repot(?:ting)?|mow(?:ing)? the lawn|plants?|flowers|prun(?:e|ing)|weeding"#),
        row("hands.and.sparkles.fill", .plain, #"初詣|参拝|お参り|宮参り|七五三|厄払い|神社|お寺|寺庙|祈福|祈祷|烧香|上香|拜佛|还愿|教[会堂]|[做去]礼拜|弥撒|ミサ|お守り|御朱印|おみくじ"#, #"church|temple|shrine|mosque|mass|worship"#),
        row("video.fill", .meet, #"视频(?:会议|通话|聊天|面谈|电话)|视频$|线上(?:会|开会|通话|讨论|见)|腾讯会议|飞书会|钉钉会|オンライン(?:会議|ミーティング|面談|打ち?合わ?せ|飲み会)|ビデオ(?:会議|通話)|リモート会議"#, #"zoom|teams|google meet|webex|skype|facetime|video (?:call|chat|conference)|webcast"#),
        row("phone.fill", .meet, #"电话|電話|通话|通話|打给"#, #"(?:phone |conference )?calls?|calling|phone|^ring(?= )"#),
        row("person.3.fill", .meet, #"(?<!見)学会(?!做|了|用)|学[术術]会[议議]|国[际際]会[议議]|シンポジウム|年会|峰会|论坛|フォーラム|大会$|カンファレンス|パネル(?:ディスカッション|討論)"#, #"symposium|conference|summit|forum|congress|convention|panel (?:discussion|talk|session)|panell?ist"#),
        row("person.2.fill", .meet, #"(?<![机機社体體都协協不误誤领領理学])[会會]$|会[议議]|开会|例会|讨论|討論|商[量谈談]|沟通|见面|碰[头面]|[约面会访洽]谈|对接|对齐|评审|复盘|拜访|来访|接待|^见(?![习识证闻])|[和跟与找].{1,8}(?:[见聊谈碰]|过[一方])|聊聊|答疑|[找约].{0,3}(?:导师|老师|教授|老板|客户)|ミーティング|打ち?合わ?せ|顔合わせ|訪問|相談|面会|座談|定例|ブレスト|待ち合わせ|集合(?![论論体住])"#, #"meetings?|mtg|^meet|meet(?:ing)? (?:with|up)|stand-?up|catch-?up|sync|1 ?[:on-]+ ?1|one[- ]on[- ]one|office hours?|kick-?off|retro|brainstorm(?:ing)?|appointment with"#),

        // 办事和家务，颜色用日历自己的
        row("pawprint.fill", .plain, #"[遛喂撸铲溜]?[猫狗]|宠物|ペット(?!ボトル)|犬|わんこ|にゃんこ|铲屎|[喂给][鱼鸟兔]|鱼食|鱼缸|水槽|餌|仓鼠|兔子|うさぎ|ハムスター"#, #"pets?|dogs?|cats?|puppy|kitten"#),
        row("scissors", .plain, #"理发|[剪烫染]头|[剪烫染护]发|剪刘海|美发|发型|理髪|散髪|美容[院室]|床屋|ヘア|パーマ|髪|^カット"#, #"hair ?cuts?|hair|barber|salon|beard"#),
        row("paintbrush.pointed.fill", .plain, #"美[甲睫]|美容(?![院室師])|做脸|化妆|护肤|ネイル|エステ|まつ[げ毛エ]|睫毛|脱毛"#, #"nails?|manicure|pedicure|facial|make-?up|waxing"#),
        row("person.text.rectangle.fill", .plain, #"签证|护照|ビザ|パスポート|在留|身份证|居住证|驾[照驶]证?|免許|证件|マイナンバー|学生证|学生証|港澳通行证|通行证|社保卡|医保卡|保険証"#, #"visa|passport|(?:driver['’]?s|driving) licen[cs]e|id card|residence card|green card"#),
        row("building.columns.fill", .plain, #"[市区]役所|役所|役場|住民票|转入|転入|転出|市政府|区政府|政务|派出所|公安局|出入境|入管|大使馆|領事館|领事馆|法院|街道办|居委会|社保局|税务局|税務署|年金|手续|手続|公证|盖章|开证明|选举|選挙|投票|転居届|届出"#, #"city hall|town hall|ward office|embassy|consulate|immigration|dmv|court|notary|vot(?:e|ing)|tax office"#),
        row("signature", .plain, #"签[约字]|[续續][约租签]|解[约約]|签.{0,4}(?:合同|协议)|合同|契約|サイン"#, #"sign(?:ing)?|contract|lease|nda|agreement"#),
        row("shippingbox.fill", .plain, #"快递|包裹|取件|寄件|宅[配急]|荷物|配達|発送|寄.{0,4}(?:东西|行李|箱|件|特产)|退货|返品|送り返"#, #"parcels?|packages?|delivery|courier|ship(?:ping|ment)?|returns?"#),
        row("envelope.fill", .plain, #"邮局|郵便|寄(?![宿生语])|明信片|はがき|年賀状|手紙|邮件|メール(?!ボ)|回信|邮票|(?<!小)切手"#, #"post office|e-?mails?|mail|letters?|postcards?|stamps?"#),
        row("box.truck.fill", .plain, #"搬[家出入走宿新]|装箱|引っ?越し?|転居"#, #"mov(?:e|ing)(?: (?:house|out|in|day)|$)|movers?|unpack(?:ing)?"#),
        row("house.fill", .plain, #"看.{0,3}(?:房|公寓|别墅|楼盘)|租房|买房|收房|交房(?!租)|退租|内[見覧]|不動産|物件|退去|装修|リフォーム|中介|房东|大家さん"#, #"(?:flat|apartment|house|room) (?:viewing|hunting|tour)|viewing|view (?:a |the )?(?:flat|apartment|house|room)|open house|landlord|real estate|realtor"#),
        row("car.fill", .plain, #"[洗修验提]车|车检|车险|年检|车[检保]|車検|洗車|車の?(?:点検|修理)|练车|学车|驾校|加油|停车|駐車|タイヤ|教習所|オイル交換|車を(?:洗|修)|机油"#, #"car (?:wash|service|inspection|repair)|oil change|driving (?:lesson|school|test)s?|parking|tires?|garage|mot|(?:re)?fuel(?:l?ing)?|(?:wash|service) (?:the |my )?car|windscreen|windshield"#),
        row("wrench.and.screwdriver.fill", .plain, #"维修|修理|修(?!改|订|士|学|课|仙|行|了|論|业|業|剪|图)|保养|安装|装(?:宽带|空调|网)|师傅上门|点検|工事|立ち?会い|取り付け|水管|漏水|组装|組み立て|换(?:门?锁|灯泡|水龙头|电池|纱窗)"#, #"repairs?|fix(?:ing)?|maintenance|install(?:ation)?|plumber|electrician|handyman|technician|assemble"#),
        row("washer.fill", .plain, #"洗衣|洗[被床]|晾|晒被|干洗|洗濯|クリーニング|コインランドリー|熨|布団を干|アイロン|叠衣"#, #"laundry|dry clean(?:ing|er['’]?s?)?|ironing|iron (?:the |my )?(?:shirts?|clothes)|fold(?:ing)? (?:the )?(?:clothes|towels|laundry)"#),
        row("trash.fill", .plain, #"垃圾|可回收|ゴミ|ごみ|断舍离|废品"#, #"trash|garbage|rubbish|recycling|bins?"#),
        row("bubbles.and.sparkles.fill", .plain, #"打扫|扫除|清洁|保洁|家政|收拾|拖地|吸尘|擦窗|整理(?:房|衣|屋|家)|掃除|片付け|换床单|洗地毯|窓拭き|擦玻璃"#, #"clean(?:ing|up| up)?|tidy(?:ing)?(?: up)?|housework|chores?|vacuum(?:ing)?|mop(?:ping)?|sweep(?:ing)?|dusting"#),
        row("banknote.fill", .plain, #"[房水电网话学会年车]费|房租|家賃|[缴付交还]款?费|[缴付还存取汇转打]钱|[付还汇]款|水电|押金|信用卡|账单|银行|銀行|ATM|换汇|両替|振込|支払|引き落とし|转账|报销|精算|报税|退税|税金|[纳納]税|確定申告|年末調整|発?工资|发薪|給料|理财|奖学金|奨学金|保険|保险"#, #"rent|bills|pay(?:ing|ment|day)?|(?<!food )bank|tax(?:es)?|invoice|refund|reimburse(?:ment)?|insurance|salary|budget|(?:transfer|send|withdraw) (?:the |some )?money|atm"#),
        row("printer.fill", .plain, #"打印|复印|印刷|コピー|扫描|スキャン|プリント|製本|装订|塑封"#, #"print(?:ing)?|photocop(?:y|ies)|scan|laminat(?:e|ing)"#),
        row("doc.text.fill", .plain, #"申请|申請|申込|申し込み|报名|応募|エントリー|简历|履歴書|填[表写]|登记|登録|注册|手册|问卷|アンケート|書類|材料|资料|資料|志望動機|自己PR"#, #"appl(?:y|ication)|forms?|regist(?:er|ration)|sign[- ]?up|resume|cv|cover letter|paperwork|survey|enrol(?:l|lment|ment)?"#),
        row("bag.fill", .plain, #"逛(?!公园)|商场|百货|购物中心|奥特莱斯|アウトレット|デパート|百貨店|[买试挑换].{0,3}(?:衣|裤|裙|鞋|外套|西装)|试穿|試着|服を|双十一|黑五|大促|セール(?!ス)|ショッピング|(?:靴|服|鞄|バッグ|スーツ|コート)を?買"#, #"mall|outlet|clothes|shoes|jeans|dress|coat|black friday|sales?|window[- ]shopping|tailor"#),
        row("cart.fill", .plain, #"买|网购|购[物买]|超市|菜场|菜市场|赶集|采购|囤货|買[いうっ]|スーパー(?![バマコ])|購入|仕入れ|コストコ|ドラッグストア|コンビニ|便利店"#, #"shopping|grocer(?:y|ies)|supermarket|buy(?:ing)?|purchase|costco|online order"#),
        row("waveform", .plain, #"录音|録音|录播客|レコーディング"#, #"podcast|studio session|voice ?over"#),
        row("video.fill", .plain, #"录[像制播屏]|直播|拍视频|剪视频|剪辑|配信|収録|動画"#, #"record(?:ing)?|live ?stream(?:ing)?|vlog|video"#),
        row("binoculars.fill", .travel, #"[观觀観]光|游览|景点|参观|見学|名所|一日游|(?<!ライブ)ツアー|citywalk|散策|街歩き"#, #"sightseeing|tours?|excursion"#),
        row("tree.fill", .life, #"公[园園]|散[步歩]|遛弯|郊游|踏青|野餐|ピクニック|赏[花樱枫]|花[见見]|樱花|[红紅][叶葉]|植物[园園]|采摘|いちご狩り|草莓|遠足"#, #"park|picnic|hanami|walk(?:ing)?|stroll|cherry blossoms?|bird ?watching"#),
        row("hand.raised.fill", .plain, #"志愿|义工|公益|ボランティア|募[捐金]|捐[款赠衣书]|清掃活動|爱心|フードバンク"#, #"volunteer(?:ing)?|charity|donat(?:e|ion)|fundraiser|food ?bank"#),
        row("figure.wave", .plain, #"[接送](?:人|站|朋友|爸|妈|父母|家人|客户|客人|老师|同学|行)|去接|迎え|見送り|お出迎え"#, #"pick(?:ing)? up|drop(?:ping)? off|see(?:ing)? off|give .{1,15} a (?:lift|ride)"#),
        row("briefcase.fill", .plain, #"上班|值班|加班|[夜早晚白]班|排班|打工|兼职|(?<![ガラロ])バイト|シフト|出勤|出社|退勤|勤務|当直|夜勤|残業|居家办公|远程办公|テレワーク|在宅|站班|当番"#, #"shifts?|on[- ]call|overtime|^work|part-?time|wfh|rota|roster"#),
        row("beach.umbrella.fill", .plain, #"[休请放年调补事]假|调休|补休|休み|休暇|有[給休]|代休|假期|寒假|暑假|^休息|お盆|带薪"#, #"days? off|time off|on leave|(?:annual|paid|parental) leave|pto|holidays?"#),
        row("moon.zzz.fill", .plain, #"睡(?![衣袋裙])|补觉|午休|昼寝|早寝|小睡|寝だめ|寝る"#, #"sleep|naps?|bedtime|(?:early|go to) (?:night|bed)"#),
        row("alarm.fill", .plain, #"早起|起床|闹钟|モーニングコール|目覚まし"#, #"wake(?:[- ]up)?|get up|alarm"#),
        row("ticket.fill", .plain, #"^活动(?=$|[:：])|イベント"#, #"^events?"#),
        row("clock.fill", .plain, #"预约|予約|预订|订位|[定订]个?座|占座|席を(?:押|取|予)"#, #"appointments?|appt|reservations?|booking|reserve"#),
    ]
    public static func of(_ title: String) -> EventKind {
        // “🦷 洗牙”“【住】……”：前面的表情和括号不算
        let t = String(title.drop { !$0.isLetter && !$0.isNumber }), r = NSRange(location: 0, length: t.utf16.count)
        for (p, tone, icon) in rules where p.firstMatch(in: t, range: r) != nil { return EventKind(tone: tone, icon: icon) }
        return EventKind(tone: .plain, icon: nil)
    }
    /// 有哪些图标，各是什么颜色
    public static let all = rules.map { EventKind(tone: $0.1, icon: $0.2) }

    private static let aside = re("[ 　]*[（(][^）)]*[）)][ 　]*")
    /// 地方不够时，名字里括号中的先省掉：“都市環境特論（水と緑） 第3回”→“都市環境特論 第3回”
    public static func short(_ name: String) -> String {
        let t = aside.stringByReplacingMatches(in: name, range: NSRange(location: 0, length: name.utf16.count), withTemplate: " ").trimmingCharacters(in: .whitespaces)
        return t.count >= 2 ? t : name
    }

    private static let turn = re("^(.{2,}?)[ 　]+(第 ?[0-9０-９一二三四五六七八九十]+ ?[回讲講次课節节场場])$")
    /// “都市環境特論 第3回”拆成名字和“第3回”
    public static func session(_ name: String) -> (name: String, turn: String)? {
        let s = name as NSString
        return turn.firstMatch(in: name, range: NSRange(location: 0, length: s.length)).map { (s.substring(with: $0.range(at: 1)), s.substring(with: $0.range(at: 2))) }
    }

    /// “截止：企画書の提出”拆成标签“截止”和名字。色块上颜色和图标已经说明是哪一类，地方留给名字
    public static func parts(_ title: String) -> (tag: String?, name: String) {
        guard let i = title.firstIndex(where: { $0 == "：" || $0 == ":" }) else { return (nil, title) }
        let a = title[..<i].trimmingCharacters(in: .whitespaces), b = title[title.index(after: i)...].trimmingCharacters(in: .whitespaces)
        guard !b.isEmpty, EventNames.tags.contains(a) || ((1...4).contains(a.count) && !a.contains(where: \.isASCII)) else { return (nil, title) }
        return (a, b)
    }
}
