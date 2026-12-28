#if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
import CulinaryIntelligence
import Foundation

@MainActor
enum ScreenshotMenu {
    static var recipes: [Recipe] {
        let japanese = Locale.preferredLanguages.first?.hasPrefix("ja") == true
        func text(_ english: String, _ japaneseText: String) -> String {
            japanese ? japaneseText : english
        }
        Pantry.ingredients = ["tomato", "garlic", "cheese", "lemon", "egg", "rice", "spaghetti", "mushroom",
                              "chicken", "spring-onion", "salmon", "basil", "olive-oil", "salt", "pepper", "honey"]
        Pantry.tools = ["pot", "pan", "knife", "spatula", "bowl", "colander", "cutting-board", "whisk"]
        let stage = UserDefaults.standard.string(forKey: "ScreenshotScreen")
        if stage == "inventory" {
            Pantry.ingredients = ["tomato", "garlic", "cheese", "lemon", "egg", "basil", "sugar", "salt", "pepper", "honey"]
        }
        if stage == "shopping" { Pantry.ingredients = ["olive-oil", "salt", "pepper"] }
        let dishes: [(String, String, String, Int, [String])] = [
            ("pasta", "Clubroom Tomato Pasta", "部室のトマトパスタ", 20, ["tomato", "spaghetti", "garlic", "basil"]),
            ("toast", "Abydos Breakfast Toast", "アビドスの朝トースト", 10, ["bread", "avocado", "egg", "pepper"]),
            ("curry", "Engineers’ Curry", "エンジニア部のカレー", 35, ["rice", "carrot", "potato", "curry-roux"]),
            ("berry", "Tea Party Pancakes", "お茶会のパンケーキ", 25, ["flour", "strawberry", "cream", "egg"]),
            ("rice", "Festival Fried Rice", "学園祭の炒飯", 15, ["rice", "egg", "spring-onion", "soy-sauce"]),
            ("salmon", "Harbor Salmon Bowl", "港町のサーモン丼", 15, ["salmon", "rice", "avocado", "cucumber"]),
            ("jam", "Library Parfait", "図書委員のベリーパフェ", 10, ["yogurt", "blueberry", "raspberry", "honey"]),
            ("bread", "Midori’s Sandwich", "ミドリのたまごサンド", 15, ["egg", "bread", "butter", "cucumber"]),
            ("cookies", "Seminar Choc Chip Cookies", "セミナーのチョコチップクッキー", 30, ["flour", "butter", "chocolate", "egg"]),
            ("soup", "Café Minestrone", "カフェのミネストローネ", 25, ["tomato", "carrot", "onion", "celery"]),
            ("lemon", "Schale Lemon Crepes", "シャーレのレモンクレープ", 25, ["lemon", "flour", "milk", "egg"]),
            ("salad", "Garden Club Salad", "園芸部のサラダ", 10, ["tomato", "cucumber", "arugula", "olives"]),
            ("risotto", "Fuuka’s Risotto", "フウカのリゾット", 30, ["rice", "mushroom", "cheese", "onion"]),
            ("stew", "Winter Club Stew", "冬合宿のシチュー", 40, ["carrot", "broccoli", "potato", "cream"]),
            ("quiche", "Afternoon Quiche", "ふたりのキッシュ", 50, ["spinach", "egg", "bacon", "cream"]),
            ("noodles", "Game Lab Noodles", "開発部の焼きそば", 15, ["egg-noodles", "carrot", "bean-sprouts", "yakisoba-sauce"])
        ]
        let fresh = [
            Ingredient(item: text("Spaghetti", "スパゲッティ"), icon: "spaghetti", amount: "180 g"),
            Ingredient(item: text("Cherry tomatoes", "ミニトマト"), icon: "cherry-tomato", amount: "250 g"),
            Ingredient(item: text("Garlic", "にんにく"), icon: "garlic", amount: text("2 cloves", "2かけ")),
            Ingredient(item: text("Fresh basil", "バジル"), icon: "basil", amount: text("8 leaves", "8枚")),
            Ingredient(item: text("Grated cheese", "粉チーズ"), icon: "cheese", amount: "20 g")
        ]
        let basics = [
            Ingredient(item: text("Olive oil", "オリーブオイル"), icon: "olive-oil", amount: text("2 tbsp", "大さじ2")),
            Ingredient(item: text("Salt", "塩"), icon: "salt", amount: text("1 tsp", "小さじ1")),
            Ingredient(item: text("Black pepper", "黒こしょう"), icon: "pepper", amount: text("A pinch", "少々"))
        ]
        let tools = [
            Tool(name: text("Knife", "包丁"), icon: "knife", required: true),
            Tool(name: text("Cutting board", "まな板"), icon: "cutting-board", required: true),
            Tool(name: text("Frying pan", "フライパン"), icon: "pan", required: true),
            Tool(name: text("Pot", "鍋"), icon: "pot", required: true)
        ]
        let tips = [
            Troubleshooting(
                problem: text("The sauce is watery", "ソースが水っぽい"),
                solution: text("Simmer uncovered until a spoon leaves a short trail in the pan.",
                               "ふたを取って煮詰めます。スプーンでなぞった跡が一瞬残ればできあがりです。")
            ),
            Troubleshooting(
                problem: text("The tomatoes taste sharp", "トマトの酸味が強い"),
                solution: text("Let the tomatoes soften for another two minutes. Add a little olive oil and taste again.",
                               "さらに2分ほど火を通し、オリーブオイルを少し加えて味を見ます。")
            ),
            Troubleshooting(
                problem: text("The spaghetti sticks together", "麺がくっつく"),
                solution: text("Toss the spaghetti with a spoonful of cooking water before adding the cheese.",
                               "チーズを加える前に、ゆで汁をスプーン1杯加えて麺をほぐします。")
            ),
            Troubleshooting(
                problem: text("The basil has lost its aroma", "バジルの香りが弱い"),
                solution: text("Save a few leaves for the table. Tear them over each plate just before serving.",
                               "仕上げ用に葉を数枚残しておき、食べる直前にちぎって散らします。")
            )
        ]
        let steps = [
            Step(title: text("Prep the tomatoes", "トマトの下ごしらえ"),
                 icons: ["cherry-tomato", "garlic", "knife", "cutting-board"], points: [
                    text("Rinse the cherry tomatoes and pat them dry.", "ミニトマトを洗い、水気をふき取ります。"),
                    text("Cut each tomato in half. Save the juices for the sauce.", "半分に切り、果汁はソース用に取っておきます。"),
                    text("Peel the garlic and slice it thinly.", "にんにくは皮をむいて薄切りにします。")
                 ]),
            Step(title: text("Simmer the sauce", "ソースを煮る"), icons: ["pan", "olive-oil", "basil"], points: [
                text("Soften the garlic in olive oil. Add the tomatoes and their juices.", "オリーブオイルでにんにくを炒め、トマトを果汁ごと加えます。"),
                text("Simmer for 8 minutes, then tear in the basil.", "8分ほど煮込み、バジルをちぎって加えます。")
            ]),
            Step(title: text("Toss and serve", "パスタを和える"), icons: ["spaghetti", "cheese"], points: [
                text("Cook the spaghetti in salted water and toss it with the sauce.", "塩を加えた湯でスパゲッティをゆで、ソースと和えます。"),
                text("Finish with cheese and black pepper.", "粉チーズと黒こしょうをかけます。")
            ])
        ]
        return dishes.enumerated().map { index, item in
            let ingredients = item.4.map { Ingredient(item: $0, icon: $0, amount: "") }
            var recipe = Recipe(id: "club-" + item.0, title: text(item.1, item.2), time: text("\(item.3) min", "\(item.3)分"),
                                serves: "2", tried: index % 3 == 0,
                                ingredients: index == 0 ? IngredientSections(supermarket: fresh, general: basics)
                                    : IngredientSections(supermarket: ingredients),
                                tools: index == 0 ? tools : [], steps: index == 0 ? steps : [],
                                troubleshooting: index == 0 && stage == "tips" ? tips : [])
            recipe.dish = Dish.planned(for: recipe, seed: recipe.id)
            return recipe
        }
    }
}
#endif
