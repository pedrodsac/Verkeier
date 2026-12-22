#if DEBUG || targetEnvironment(simulator)
import Foundation

/// Walks and bike rides between the stops of the simulated lines. Shapes and
/// turns were calculated once by the app from its own street map.
nonisolated extension SimulatedWalk {
    static let toTheater = SimulatedWalk(
        from: .init(name: "Rue des Glacis", latitude: 49.620288, longitude: 6.121285),
        to: SimulatedLine.tram.stops[0].point,
        shape:
            #"_sqs}AisrtJdFyLvFyM_AkAbTig@zBuFv@gBcLcQEJy@wAYc@nWmd@fg@m{@tUaa@dAmBzAxCxCaD~@eAvA{AYcC|U{JVpBPpAX~BRxAR`BR|AZ`CjMsF"#,
        turns: [
            .init(.left, 42),
            .init(.right, 46, "Place Auguste Laurent"),
            .init(.right, 161),
            .init(.right, 384),
            .init(.left, 391),
            .init(.slightLeft, 406),
            .init(.right, 417),
            .init(.right, 460),
            .init(.left, 488),
        ]
    )
    static let toBusStation = SimulatedWalk(
        from: SimulatedLine.tram.stops[8].point,
        to: SimulatedLine.bus211.stops[0].point,
        shape:
            #"}aot}Agu}wJuCuAmFeAuEu@[jA[pAoBbAcD|@eAfBkC|D}EvFcA|AwAxBe@`Al@|AbAjBr@vAzCpGv@bBgMnSiHbL"#,
        turns: [
            .init(.left, 102),
            .init(.right, 134),
        ]
    )
    static let mierchenToHome = SimulatedWalk(
        from: SimulatedLine.bus211.stops[2].point,
        to: .init(name: "Home", latitude: 49.697051, longitude: 6.246307),
        shape:
            #"gslx}Aiyg|JfDl@~I`Bd[hGtDdBpCxB~CxErA}A|CsCnC[dDL`_@nGbEBhPyAdHHtHtAfJtC"#
    )
    /// One stop too far.
    static let freinenToHome = SimulatedWalk(
        from: SimulatedLine.bus211.stops[3].point,
        to: .init(name: "Home", latitude: 49.697051, longitude: 6.246307),
        shape:
            #"wbtx}Amdj|J~C~@zKbD^JvS|FxD`AlxAfYhB\~iA`VjM~BdGhA~GnA~I`Bd[hGtDdBpCxB~CxErA}A|CsCnC[dDL`_@nGbEBhPyAdHHtHtAfJtC"#
    )
    static let toCoque = SimulatedWalk(
        from: SimulatedLine.tram.stops[4].point,
        to: .init(name: "d’Coque", latitude: 49.624300, longitude: 6.155300),
        shape:
            #"}svs}A{|rvJmHoVu`@ylAWw@_DiJ_@sAqg@kBOnFc@`MInCM`Dg@fS"#,
        turns: [
            .init(.left, 161),
            .init(.left, 233),
        ]
    )
    /// The last stop on foot, along the tram.
    static let europaparlamentToCoque = SimulatedWalk(
        from: SimulatedLine.tram.stops[3].point,
        to: toCoque.destination,
        line: SimulatedLine.tram.path.slice(from: SimulatedLine.tram.along[3], to: SimulatedLine.tram.along[4])
            + toCoque.path.coordinates
    )
    static let toWalferdange = SimulatedWalk(
        from: .init(name: "Rue de Dommeldange", latitude: 49.663693, longitude: 6.133554),
        to: SimulatedLine.regionalExpress.stops[0].point,
        shape:
            #"ykfv}AcrjuJ|i@zKjAh@jANpARp@NZ_FRkDnEx@z@PdQlDvWhFjAg@b@aARgC~@F`AFh@mDzBknCBiDB}BOSToAf@kAt@o@|ACtBD~Cl@LmBH}AaHgAu@A_AFs@V{@p@a@d@cLqB"#,
        turns: [
            .init(.crossing, 94),
            .init(.right, 108),
            .init(.crossing, 214),
            .init(.left, 221),
            .init(.crossing, 436),
            .init(.left, 443),
        ]
    )
    static let walferdangeToHome = SimulatedWalk(
        from: SimulatedLine.trainToEttelbruck.stops[2].point,
        to: .init(name: "Home", latitude: 49.663700, longitude: 6.133500),
        shape:
            #"odcv}AurouJbLpB`@e@z@q@r@W~@Gt@@`HfAI|AMlB_Dm@uBE}ABu@n@g@jAUnANRC|BChD{BjnCi@lDaAG_AGSfCc@`AkAf@wWiFeQmD{@QoEy@SjD[~Eq@OqASkAOkAi@}i@{K"#,
        turns: [
            .init(.crossing, 55),
            .init(.right, 63),
            .init(.crossing, 278),
            .init(.left, 285),
            .init(.crossing, 390),
            .init(.right, 405),
        ]
    )
    static let toEttelbruckBus = SimulatedWalk(
        from: SimulatedLine.regionalExpress.stops[2].point,
        to: SimulatedLine.bus180.stops[0].point,
        shape:
            #"}gna~AenwsJ_@xAg@jBvEnHZfCbAtAv@EvDvFiD~Gs@bGn@vDrD`CxB~DlBzElAv@dBRjN_AtDY[xCYxBuAB"#,
        turns: [
            .init(.right, 51),
            .init(.slightLeft, 65, "Place de la Gare"),
            .init(.left, 81, "Place de la Gare"),
            .init(.right, 160, "Place de la Gare"),
            .init(.slightRight, 166),
        ]
    )
    static let diekirchTrainToHome = SimulatedWalk(
        from: SimulatedLine.trainToDiekirch.stops[1].point,
        to: .init(name: "Home", latitude: 49.866500, longitude: 6.156500),
        shape:
            #"ewnb~A{prvJ??rCqEhBgAeCaLiFqTsAkGqDsQuJmc@a@kBqDoPGS_CsKc@iByAdAaCdB_SvNqTlOiBoDiYyj@{AgBaBo@U?"#,
        turns: [
            .init(.left, 17, "Avenue de la Gare"),
            .init(.left, 191, "Rue de la Brasserie"),
            .init(.right, 287, "Rue du Gymnase"),
        ]
    )
    static let diekirchBusToHome = SimulatedWalk(
        from: SimulatedLine.bus180.stops[6].point,
        to: .init(name: "Home", latitude: 49.866500, longitude: 6.156500),
        shape:
            #"grnb~AohpvJoAuO}AkRBkDTaDzAgElCaCtEaEkEiQeCaLiFqTsAkGqDsQuJmc@a@kBqDoPGS_CsKc@iByAdAaCdB_SvNqTlOiBoDiYyj@{AgBaBo@U?"#,
        turns: [
            .init(.left, 86, "Avenue de la Gare"),
            .init(.left, 283, "Rue de la Brasserie"),
            .init(.right, 380, "Rue du Gymnase"),
        ]
    )
    static let toHackin = SimulatedWalk(
        from: .init(name: "Weimershof", latitude: 49.631200, longitude: 6.172700),
        to: SimulatedLine.bus7.stops[0].point,
        shape:
            #"g{ft}AicwwJzRj_@zAqB|BjEt_@dt@"#,
        turns: [
            .init(.left, 51),
            .init(.right, 57, "Rue Edward Steichen"),
        ]
    )
    static let toOffice = SimulatedWalk(
        from: SimulatedLine.bus25.stops[4].point,
        to: .init(name: "Office", latitude: 49.626500, longitude: 6.157500),
        shape:
            #"wn`t}Acr|vJzAnCjObWf|@puA"#,
        turns: [
            .init(.slightLeft, 7)
        ]
    )
    static let toBikeStation = SimulatedWalk(
        from: .init(name: "Rue des Glacis", latitude: 49.620300, longitude: 6.121300),
        to: BikeShareStation.theater.location,
        shape:
            #"_sqs}AisrtJdFyLvFyM_AkAbTig@zBuFv@gBcLcQEJy@wAYc@nWmd@fg@m{@tUaa@dAmBcAqBeAuBuBcEjDcFrAoBj@{@tEoBlB{@\xBf]iO`YaMj@UfCiApBaAdA}Cv@Ux@SxF{A"#,
        turns: [
            .init(.left, 42),
            .init(.right, 46, "Place Auguste Laurent"),
            .init(.right, 161),
            .init(.crossing, 384),
            .init(.crossing, 405),
            .init(.slightRight, 581, "Rond-Point Robert Schuman"),
        ]
    )
    /// A bike ride. Its turns are not announced.
    static let byBike = SimulatedWalk(
        from: BikeShareStation.theater.location,
        to: BikeShareStation.philharmonie.location,
        shape:
            #"cfks}Aqj|tJ|Ac@`D{@p@oAjAuBmAeOmRu`CsAqD{@cCg@qDIuAeBcUak@clHaAkMeEik@XoOwAgSwByZaA}Ea@wBeBck@c@oJa@uGaGgpAo@_Kw@qJ{AkPeHmn@{ByXyEsp@UiGMmCkCkE}BwVy@{I"#
    )
    static let toMudam = SimulatedWalk(
        from: BikeShareStation.philharmonie.location,
        to: .init(name: "Mudam", latitude: 49.618000, longitude: 6.140300),
        shape:
            #"cios}A{k{uJx@zI|BvVjCjELlCThGXEjB[xAvB`EzNXtCDfCl@xGb@|En@lCz@pAlAv@tAJhDq@~EuAtPwD"#,
        turns: [
            .init(.left, 66),
            .init(.slightRight, 74),
        ]
    )
    static let toFunicular = SimulatedWalk(
        from: SimulatedLine.tram.stops[1].point,
        to: PafendallFunicularConnection.upper,
        shape:
            #"gons}A_vpuJhA~Nh@dHiAZiAZYgDqBf@XjDI`LEnDmDKqDKCvBnAD"#,
        turns: [
            .init(.right, 29),
            .init(.right, 38, "Avenue John F. Kennedy"),
            .init(.left, 44),
            .init(.left, 50),
            .init(.right, 78),
            .init(.left, 98),
            .init(.left, 102),
        ]
    )
    static let funicularToTrain = SimulatedWalk(
        from: PafendallFunicularConnection.lower,
        to: SimulatedLine.trainToEttelbruck.stops[0].point,
        shape:
            #"waos}AgaiuJ]A?`B`BXBxEEmLAmB"#,
        turns: [
            .init(.left, 1),
            .init(.left, 5),
            .init(.right, 10),
            .init(.lift, 18),
        ]
    )
    /// Every kind of turn there is. The path is real, most turns are not.
    static let everyTurn = SimulatedWalk(
        from: .init(name: "Rue du Fossé", latitude: 49.610818, longitude: 6.131709),
        to: .init(name: "Plateau du Rham", latitude: 49.608808, longitude: 6.136792),
        shape:
            #"cc_s}Ay~fuJaAXaFnAeAPeAL}SdAyCwYsAyPGwB?qB`@uPv@uZl@gJ`@gEd@eM@QPwEj@kNJyCpBE|Bq@zB}AhMiLHGj@Sv@Iv@LlMhGv@ZpAj@vBn@~KrBt@PlBZtHd@vABbJCjEUvAOdJuBbJ_DbFoCnVmRfJgHxDoG|DqFv@aC\iCN_FqAcAaA}A_BaDwAyDUq@sE}MyAgEeCqHxE{FzHsLnDqHb@eBl@_CpBwHbAiClAmCr@}Az@cCxAkGjAgGvB{SpAwUDgX]mKu@qMYwE?Mp@a@NHHXj@Yi@iAoCjB{DhBcAKqCJl@pSo@FArEWdA}@|HwBvQyDhTwClJwFfD_CzA_C|@oBJkE`FeFvJv@p@xJjHl@`BdD^"#,
        turns: [
            .init(.right, 61, "Rue du Curé"),
            .init(.crossing, 224),
            .init(.right, 245, "Rue Large"),
            .init(.slightRight, 301, "Rue Large"),
            .init(.slightLeft, 607, "Rue Münster"),
            .init(.sharpRight, 682, "Bisserwee"),
            .init(.lift, 760),
            .init(.stairs, 845),
            .init(.turnAround, 931),
            .init(.left, 967),
            .init(.escalator, 1_040),
            .init(.sharpLeft, 1_150),
        ],
        isScripted: true
    )
}
#endif
