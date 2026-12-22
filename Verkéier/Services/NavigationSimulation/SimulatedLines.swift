#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Lines the simulated rider can take. Stops, shapes and the seconds between
/// stops come from the national timetable of December 2026, with shapes
/// simplified to about 3 m. When they run is made up in ``SimulatedTripBuilder``.
nonisolated extension SimulatedLine {
    /// T1 from Theater to the airport.
    static let tram = SimulatedLine(
        id: "tram",
        name: "T1",
        mode: .tram,
        headsign: "Luxembourg, Findel - Luxembourg Airport",
        stops: [
            .init("Limpertsberg, Theater (Tram)", 49.617642, 6.125338, after: 0),
            .init("Kirchberg, Rout Bréck - Pafendall (Tram)", 49.618697, 6.136686, after: 150),
            .init("Kirchberg, Philharmonie / Mudam (Tram)", 49.619486, 6.142026, after: 230),
            .init("Kirchberg, Europaparlament / Parlement Européen", 49.620801, 6.148305, after: 310),
            .init("Kirchberg, Coque", 49.622784, 6.154282, after: 390),
            .init("Kirchberg, Universitéit", 49.626011, 6.160756, after: 470),
            .init("Kirchberg, Nationalbibliothéik", 49.629243, 6.166025, after: 560),
            .init("Kirchberg, Alphonse Weicker (Tram)", 49.632177, 6.170827, after: 640),
            .init("Kirchberg, Luxexpo", 49.635423, 6.175902, after: 730),
            .init("Senningerberg, Héienhaff P+R", 49.641606, 6.218337, after: 1050),
        ],
        shape:
            #"kmls}AkoztJ|B_AJ`BQ_BvT{J`E}GhA_JaQu_Cw@a_Aqr@{}I_L{l@qRcdC}Hsm@gd@}xFbA[eA\sc@yiEak@_xDz@i@{@j@oa@uwByl@khC{j@crBp@u@q@r@}x@sdC}i@mwAybBurDd@}@e@|@ukEwlIn@oAo@jAwhCy~E}k@ujAj@eAk@dAkV}d@suCgxF{w@ow@it@wwBwJonAtBuaBiDal@uOsi@aj@mq@aI{TuC}Q_@u`@|Ly~AEqq@_P_rC{NyqAkLcq@uXaeAkrAchDcS}m@c^ccB_Lyy@aH{{@gq@ahQiDikCvDivIhHec@di@geA"#
    )
    static let bus211 = SimulatedLine(
        id: "bus211",
        name: "211",
        mode: .bus,
        headsign: "Echternach, Gare Centre",
        stops: [
            .init("Kirchberg, Gare routière Luxexpo", 49.636375, 6.174766, after: 0),
            .init("Gonderange, Am Duerf", 49.693275, 6.244421, after: 602),
            .init("Gonderange, Mierchen", 49.699653, 6.246811, after: 677),
            .init("Junglinster, Op de Fréinen", 49.703465, 6.248023, after: 715),
            .init("Junglinster, P+R", 49.718635, 6.269508, after: 1015),
        ],
        shape:
            #"wmqt}A_s{wJlNcZnAbCoAcC|^eo@vG}ElRqB~FyKz@eK_F_RcJeCiPuQeb@ocAqEmV{C{i@`@}w@tF{k@nP{n@fSgb@`[o]vs@mVv`@aArPnC~NvLbGtTLpQyCvPuErIsJvF{XFeq@}Kwh@sPkw@sd@et@ip@gh@qr@sm@_nAcK}\uF}]}@cy@pQadBj@ia@cHwk@uRg`@kScPyRqD}I\iT~IqTjW{^znAwXla@kT|LcdAfXc{JnaC{f@~FsSSmPqD{m@c[wKaAgRzDqe@~`@aGn@mTkJya@ks@yg@so@ceKu}LofAsxAesHweJaVeU}bCgdBws@kl@ex@o{@em@{|@oc@mz@k_@{_AovAkuEmh@czAeT{f@io@mkAmsAqfBs_KglL{eAuvAwbAocBgr@}yAor@ugByhG{_Qk\my@kB}NwNu\N_Gia@gz@{p@onBkBaHfAyAgAzAgEkJkAaNwg@y[wtCgj@iSiOqXsI{Q_BmVtAgd@}GaKlGgNyLc{@gPTuEUtEewDgv@yv@yUn@}Go@|Gc}@uYsHmImFcRz@o[w@yRaLgo@RcGnDFxdBgp@~[qFzTvEvIpLxKxB`IcI~A_QkEmPkGeDss@{qFml@arCo`@stA{n@gfByTkf@id@us@ah@{h@aVkPo{@i_@yiBai@yz@y\uUwK{_BghA{pB__BmLwP}mAidAoNo\yIks@eGeLmFeD{JYmItGyk@j~AqZvp@_RsCsWeb@xBqGdOqL`D|L"#
    )
    static let bus201 = SimulatedLine(
        id: "bus201",
        name: "201",
        mode: .bus,
        headsign: "Echternach, Gare Centre",
        stops: [
            .init("Kirchberg, Gare routière Luxexpo", 49.636375, 6.174766, after: 0),
            .init("Gonderange, Am Duerf", 49.693275, 6.244421, after: 619),
            .init("Gonderange, Mierchen", 49.699653, 6.246811, after: 700),
            .init("Junglinster, Op de Fréinen", 49.703465, 6.248023, after: 738),
        ],
        shape:
            #"wmqt}A_s{wJlNcZnAbCoAcC|^eo@vG}ElRqB~FyKz@eK_F_RcJeCiPuQeb@ocAqEmV{C{i@`@}w@tF{k@nP{n@fSgb@`[o]vs@mVv`@aArPnC~NvLbGtTLpQyCvPuErIsJvF{XFeq@}Kwh@sPkw@sd@et@ip@gh@qr@sm@_nAcK}\uF}]}@cy@pQadBj@ia@cHwk@uRg`@kScPyRqD}I\iT~IqTjW{^znAwXla@kT|LcdAfXc{JnaC{f@~FsSSmPqD{m@c[wKaAgRzDqe@~`@aGn@mTkJya@ks@yg@so@ceKu}LofAsxAesHweJaVeU}bCgdBws@kl@ex@o{@em@{|@oc@mz@k_@{_AovAkuEmh@czAeT{f@io@mkAmsAqfBs_KglL{eAuvAwbAocBgr@}yAor@ugByhG{_Qk\my@kB}NwNu\N_Gia@gz@{p@onBkBaHfAyAgAzAgEkJkAaNwg@y[wtCgj@iSiOqXsI{Q_BmVtAgd@}GaKlGgNyLc{@gPTuEUtEsI}AwfDgq@ik@aP"#
    )
    /// Goes on as ``bus25`` at its last stop.
    static let bus7 = SimulatedLine(
        id: "bus7",
        name: "7",
        mode: .bus,
        headsign: "Kirchberg, Poutty Stein",
        stops: [
            .init("Weimershof, Joseph Hackin", 49.630220, 6.171356, after: 0),
            .init("Kirchberg, Hôpital", 49.632589, 6.175166, after: 70),
            .init("Kirchberg, Gare routière Luxexpo", 49.636375, 6.174766, after: 200),
            .init("Kirchberg, Poutty Stein", 49.635586, 6.168967, after: 310),
        ],
        shape:
            #"k`et}AyktwJsFkKxAuCyAtCgeCyxE~A_D_B~C_jAyxB_W{m@mLyIuUdDuc@nb@{VxEkG`GiHrg@__@|m@iXjm@gBeCfBdCkRxq@aQjkAqE~j@eAp|@`CvLl_@vB~LvG|gAlmB"#
    )
    static let bus25 = SimulatedLine(
        id: "bus25",
        name: "25",
        mode: .bus,
        headsign: "Dommeldange, Gare routière",
        stops: [
            .init("Kirchberg, Poutty Stein", 49.635586, 6.168967, after: 0),
            .init("Kirchberg, Chambre des Métiers", 49.633601, 6.168002, after: 60),
            .init("Kirchberg, Réimerwee", 49.632365, 6.167478, after: 90),
            .init("Kirchberg, Albert Borschette", 49.628599, 6.162475, after: 180),
            .init("Kirchberg, Coudenhove-Kalergi", 49.627907, 6.159205, after: 220),
            .init("Kirchberg, prov. Konrad Adenauer", 49.629290, 6.157885, after: 300),
        ],
        shape:
            #"iiot}AolowJ~gAdqBtk@_`AjAlCkAmCb]{j@bu@vvAcApBbAqB~m@bkA~Wbx@g@jHpAtGhDxCdE]xn@pu@hbAxw@pV|Wp_@ns@{AxCzAyCn}@tcBkp@fz@kG~Fo@eCn@dCckA`iA"#
    )
    static let regionalExpress = SimulatedLine(
        id: "regionalExpress",
        name: "RE",
        mode: .train,
        headsign: "Troisvierges, Gare",
        stops: [
            .init("Walferdange, Gare", 49.662030, 6.136207, after: 0),
            .init("Mersch, Gare", 49.751844, 6.110298, after: 480),
            .init("Ettelbruck, Gare", 49.847968, 6.107725, after: 1140),
            .init("Goebelsmühle, Gare", 49.921142, 6.053422, after: 1740),
        ],
        shape:
            #"cbcv}AcfpuJgwQwmD_z@uNolA}FufArFc_@fGovOfeDgxBpPcwBiAo|@kHsx@}O{x@qe@kwAyuA_n@ke@{p@{Xov@qPyn@qFijDzAi`AtBgaApJk}Clp@y\lLyp@x`@me@|g@}\|i@a[bw@oeAxeEg]j~@u{AdmCw]jb@c^hYgY`Pyn@hQqmFte@}`@lKou@jb@uaFp{Dcr@`c@cn@lUkw@bNcvLboAws@zMmk@~RagAfq@}yKdkLod@x`@sh@dYgu@fQicJbnAuaFtEmy@oHisAB?|A?}AkqAjCadA`L}hBvFw]tG{e@rR{}AvbAo_@pMkWfDqg@sAwh@wO{gCc{Agj@uUqj@qIu}C{Fqp@fGcb@tKqg@bTis@zm@ymA`~Ayj@`a@ic@`O{[jDmZHa^}Dk]yKwe@qYgb@ic@sXce@cTgj@mOgo@qJss@cRwbCiUgjAiTmj@kYad@im@eg@k`@_OqbAyUkb@qCia@lCua@zKoOpIi{AnoAc`@|Qur@zIkb@{C_`@gMye@c]yTkXgy@i}Ae]eg@id@s`@w^uP}c@wIil@WkVpDeuAz`@ac@bEga@kAka@oJ}g@cXyZyXcpA_yAg\aVua@{OcW_Fs^k@cc@hE}T|EsVtLaf@|\uWx[c_@lt@aYpeAkk@xpDgKtd@{`@vcAwb@hl@uS~Qmf@hVs_Hd~A{l@|_@adA|z@y]h[{[b`@aWxb@g_@~w@yVp{@yNf_Asx@`pHeY|eAkJbTmYlc@eh@hc@o`@pOigHrlBelApQ_{@~AauLuIuiAmNeoFezAmh@_W_pHc|E}aAot@qsA{kA}o@qq@sm@{{@q~@oeB{z@snAaCtDvByDymAoeBec@wa@u[qSwf@yT}YkHyQ{Bm]d@al@lQgiCp_BauA~tAeg@z`@oe@lS{m@zFud@uCauQm~Dmy@mJa[_@kd@zAuq@`K{o@rSg`Ajh@ylCvxBwy@rjAcj@po@u`@j[wf@|Tkj@bIue@aAebCej@_k@yEmYh@eu@fTci@v`@kzSljQmbAbnA_d@pq@}|EffJo[xh@_p@~m@yhFzvCwc@|`@o_@~n@i[fv@a`@lmAwR|e@gf@zu@a^`Zu^pQyc@vIqs@cAyq@kU}pAgz@mZwJqb@mE_c@~Awa@vKq_@xTs\v\uXlc@i[hz@ogDzeLwP~y@iIfq@_Fl|@sM`nExA|w@~S~tDKveA{D~r@iJls@su@h}D"#
    )
    static let trainToDiekirch = SimulatedLine(
        id: "trainToDiekirch",
        name: "RB",
        mode: .train,
        headsign: "Diekirch, Gare",
        stops: [
            .init("Ettelbruck, Gare", 49.847968, 6.107725, after: 0),
            .init("Diekirch, Gare", 49.864733, 6.154070, after: 300),
        ],
        shape:
            #"qgna~AsaxsJfAwByxBoaD_Pkd@wIii@}Ber@IwtSgHkpA{RqdAqyD_vKab@qbAymOmxXie@maAmZqdA_Nmy@ok@aaHx@W"#
    )
    static let trainToEttelbruck = SimulatedLine(
        id: "trainToEttelbruck",
        name: "RB",
        mode: .train,
        headsign: "Ettelbruck, Gare",
        stops: [
            .init("Pfaffenthal-Kirchberg, Gare", 49.618936, 6.132919, after: 0),
            .init("Dommeldange, Gare", 49.633834, 6.136892, after: 120),
            .init("Walferdange, Gare", 49.662030, 6.136207, after: 360),
            .init("Heisdorf, Gare", 49.675100, 6.139417, after: 480),
        ],
        shape:
            #"q}ns}AeliuJaxAm\ou@{Fix@fI}tBpz@sf@vL{r@hAia@_GmZeK{^mUeuAmxAciDskCye@qSkr@{HcXp@ux@lMKuAHzAerAfUqi@rBq_IMorHcTquAVor@pEwaArOc`E~uAc|@vTeh@`Gmx@VmaAuK_rJeoBq|S}}DolA}FaqA~H"#
    )
    static let bus180 = SimulatedLine(
        id: "bus180",
        name: "180",
        mode: .bus,
        headsign: "Bitburg, ZOB",
        stops: [
            .init("Ettelbruck, Gare routière", 49.847235, 6.106127, after: 0),
            .init("Erpeldange-sur-Sûre, Um Dreieck", 49.850831, 6.114979, after: 120),
            .init("Ingeldorf, Cactus", 49.851446, 6.127122, after: 205),
            .init("Ingeldorf, Café de la Station", 49.853414, 6.131374, after: 252),
            .init("Ingeldorf, Walebroch", 49.858133, 6.139583, after: 317),
            .init("Diekirch, Lorentzwues", 49.860182, 6.145557, after: 357),
            .init("Diekirch, Gare routière", 49.864488, 6.152860, after: 440),
        ],
        shape:
            #"yzla~AkdusJkVn@wFcPyG}@uj@js@oElAaDoByMad@a~@wuEyIsMsa@gOqRmQeOeZwGma@]yZhCalA|Cg`@~F}KzCcZ|Pug@~BxBaCsB|s@wfDtNa}@~I{rAZgs@qB}dBfGiWe@iQcFmLsK{CsDsG}^emAwyAqaEjBgCkBfCiwBkbGtBwCuBvC}h@ooAcpDstGga@i}@eW{{@|BsB}BrB_ByGcz@y}E{\ggAwg@ujA`BoCaBnC_xCazGqHdE_HsBwmAicAaEmz@fCw@gCv@oCw\"#
    )
}
#endif
