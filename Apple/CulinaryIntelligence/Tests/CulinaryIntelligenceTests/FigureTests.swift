import Foundation
import Testing
@testable import CulinaryIntelligence

struct FigureTests {
    @Test(arguments: [
        ("½ tsp", "1 tsp"),
        ("1½ cups", "3 cups"),
        ("1 1/2 cups", "3 cups"),
        ("1/2 tsp", "1 tsp"),
        ("2 to 3 tbsp", "4 to 6 tbsp"),
        ("1,000 ml", "2000 ml"),
        ("0.25 g", "0.5 g"),
        ("大さじ２", "大さじ4"),
        ("大さじ一", "大さじ2"),
        ("一つまみ", "2つまみ"),
        ("3分の1カップ", "0.67カップ"),
        ("300 g（一口大）", "600 g（一口大）"),
        ("少々", "少々"),
    ])
    func doublesAnAmount(_ amount: String, _ doubled: String) {
        #expect(Recipe.scaled(amount, by: 2) == doubled)
    }

    @Test(arguments: [
        ("25 min", 25),
        ("1.5 hours", 90),
        ("1 1/2 hours", 90),
        ("1½ hours", 90),
        ("1 h 30 min", 90),
        ("10 to 15 min", 15),
        ("1 to 2 hours", 120),
        ("1-2 hours", 120),
        ("1 1/2 to 2 hours", 120),
        ("45 min to 1 hour", 60),
        ("1 h 30 min to 2 h", 120),
        ("1 hour to 1 hour 30 min", 90),
        ("20 min prep, 1 hour cooking", 80),
        ("1時間30分", 90),
        ("1〜2時間", 120),
        ("1時間から2時間", 120),
        ("1時間から1時間30分", 90),
        ("２５分", 25),
    ])
    func readsMinutes(_ time: String, _ minutes: Int) {
        #expect(Recipe.minutes(in: time) == minutes)
    }

    @Test(arguments: [
        ("Rest for 1/2 hour.", [1800]),
        ("Simmer for 1 1/2 hours.", [5400]),
        ("Simmer for 1 hour 20 minutes.", [4800]),
        ("6分から8分煮ます。", [360]),
        ("水を3分の1まで煮詰めます。", []),
        ("3分の1を加え、5分煮ます。", [300]),
    ])
    func readsWaits(_ point: String, _ seconds: [Int]) {
        #expect(Step(title: "", points: [point]).durations == seconds.map { .seconds($0) })
    }

    @Test(arguments: [
        ("Bake at 350 to 375°F.", "Bake at 175 to 190°C."),
        ("Bake at 350°F.", "Bake at 175°C."),
        ("Heat to 350-375 °F.", "Heat to 175 to 190°C."),
    ])
    func convertsFahrenheit(_ line: String, _ metric: String) {
        #expect(Measures.metric(line) == metric)
    }
}
