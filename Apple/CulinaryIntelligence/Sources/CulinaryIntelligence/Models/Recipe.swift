import Foundation

/// One recipe, shaped exactly like the JSON files in the One-Pan Food site's `recipes` folder.
/// Property order matters: it is the key order written back out to disk, which `Recipe.json`
/// follows. Files are read here and written there, so nothing else has to agree on the order.
public nonisolated struct Recipe: Decodable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public var time: String
    public var serves: String
    /// Written only when the recipe has been cooked, always as `true`.
    public var tried: Bool?
    /// The dish the recipe's icon draws, worked out when the recipe is written and again when
    /// the cook asks for it. The site's schema has no such key; a recipe without one is drawn
    /// from a dish worked out on the spot.
    public var dish: Dish?
    public var ingredients: IngredientSections
    public var tools: [Tool]
    public var steps: [Step]
    public var troubleshooting: [Troubleshooting]

    public init(
        id: String,
        title: String,
        time: String,
        serves: String,
        tried: Bool? = nil,
        dish: Dish? = nil,
        ingredients: IngredientSections,
        tools: [Tool],
        steps: [Step],
        troubleshooting: [Troubleshooting]
    ) {
        self.id = id
        self.title = title
        self.time = time
        self.serves = serves
        self.tried = tried
        self.dish = dish
        self.ingredients = ingredients
        self.tools = tools
        self.steps = steps
        self.troubleshooting = troubleshooting
    }

    /// The minute count behind `time`, used for sorting. Unreadable values sort last.
    public var minutes: Int {
        Recipe.minutes(in: time) ?? Int.max
    }

    /// `time` as the reader's language writes a duration: "25 min" in English, "25分" in
    /// Japanese. Recipe files carry whatever the recipe was written with, so a time nothing
    /// can be read out of is shown as it stands.
    public var formattedTime: String {
        Recipe.formatTime(time)
    }

    /// The same formatting for a time that has not been saved to a recipe yet.
    public static func formatTime(_ time: String) -> String {
        guard let minutes = minutes(in: time) else { return time }
        return Duration.seconds(minutes * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated)
        )
    }

    /// The minutes a written time comes to, read out of text such as "25 min", "1 h 30 min",
    /// or "25分". A range keeps its later figure, so "10 to 15 min" is a quarter of an hour.
    public static func minutes(in time: String) -> Int? {
        var counts: [(value: Double, unit: String)] = []
        let characters = Array(time.lowercased())
        var index = 0
        while index < characters.count {
            guard let figure = figure(in: characters, from: index) else {
                if !counts.isEmpty { counts[counts.count - 1].unit.append(characters[index]) }
                index += 1
                continue
            }
            counts.append((figure.value, ""))
            index = figure.end
        }
        guard !counts.isEmpty else { return nil }
        var hours = 0.0
        var minutes = 0.0
        for (index, count) in counts.enumerated() {
            if isHours(count.unit) {
                // "1 to 2 hours" and "45 min to 1 hour" start with a figure this one replaces.
                if index > 0, startsRange(counts[index - 1].unit) { minutes = 0 }
                hours = count.value
            } else {
                minutes = count.value
            }
        }
        return Int(exactly: (hours * 60 + minutes).rounded())
    }

    private static func startsRange(_ unit: String) -> Bool {
        unit.contains(#/(?:\b(?:to|or)|[-–~〜～]|から)\s*$/#)
    }

    private static func isHours(_ unit: String) -> Bool {
        let unit = unit.trimmingCharacters(in: .whitespaces)
        return unit.hasPrefix("h") || unit.hasPrefix("時")
    }
}

/// The three ingredient sections. A section is written only when it holds entries.
public nonisolated struct IngredientSections: Decodable, Hashable {
    public var supermarket: [Ingredient]?
    public var general: [Ingredient]?
    public var optional: [Ingredient]?

    public init(supermarket: [Ingredient]? = nil, general: [Ingredient]? = nil, optional: [Ingredient]? = nil) {
        self.supermarket = supermarket
        self.general = general
        self.optional = optional
    }

    public var all: [Ingredient] { (supermarket ?? []) + (general ?? []) + (optional ?? []) }

    public var isEmpty: Bool {
        (supermarket?.isEmpty ?? true) && (general?.isEmpty ?? true) && (optional?.isEmpty ?? true)
    }
}

public nonisolated struct Ingredient: Decodable, Hashable, Identifiable {
    public var item: String
    public var icon: String
    public var amount: String
    public var note: String?

    public init(item: String, icon: String, amount: String, note: String? = nil) {
        self.item = item
        self.icon = icon
        self.amount = amount
        self.note = note
    }

    public var id: String { item + amount }
}

public nonisolated struct Tool: Decodable, Hashable, Identifiable {
    public var name: String
    public var icon: String
    public var required: Bool
    public var note: String?

    public init(name: String, icon: String, required: Bool, note: String? = nil) {
        self.name = name
        self.icon = icon
        self.required = required
        self.note = note
    }

    public var id: String { name }
}

public nonisolated struct Step: Decodable, Hashable, Identifiable {
    public var title: String
    /// The ingredient and tool icon paths this step works with, shown as a strip above its points.
    public var icons: [String]?
    public var points: [String]

    public init(title: String, icons: [String]? = nil, points: [String]) {
        self.title = title
        self.icons = icons
        self.points = points
    }

    public var id: String { title }
}

public nonisolated struct Troubleshooting: Decodable, Hashable, Identifiable {
    public var problem: String
    public var solution: String

    public init(problem: String, solution: String) {
        self.problem = problem
        self.solution = solution
    }

    public var id: String { problem }
}

extension Recipe {
    /// Turns a title into the kebab-case id the schema uses for file names and image paths.
    public static func makeID(from title: String) -> String {
        let slug = title.lowercased()
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }
            .joined()
            .split(separator: " ")
            .joined(separator: "-")
        return slug.isEmpty ? "recipe-\(Int(Date.now.timeIntervalSince1970))" : slug
    }
}

extension Step {
    /// A step title with its case, spacing, and punctuation dropped, so "Brown the pork" and
    /// "Brown the pork." are read as the one step. It catches a title written twice, which is
    /// the repeat worth dropping on sight. A repeat written two different ways is left in, since
    /// deleting a step on a guess costs more than keeping one that reads close to its
    /// neighbour.
    public static func comparable(_ title: String) -> String {
        title.lowercased()
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }
            .joined()
            .split(separator: " ")
            .joined(separator: " ")
    }

    /// Words that say nothing about which ingredient or tool a step reaches for.
    private static let ignored: Set<String> = [
        "about", "chopped", "cooking", "cut", "diced", "dried", "fine", "finely", "fresh",
        "ground", "large", "leave", "medium", "plain", "sliced", "small", "steamed", "thick",
        "thin", "whole",
    ]

    /// Words that are part of a name but too common in a method to put an icon on a step by
    /// themselves: "turn dark red" is no call for dark soy sauce, "the sauce thickens" none for
    /// soy sauce, and a baking sheet none for baking soda. Only the icons leave them out, so
    /// what an edit takes a step to name is unchanged.
    private static let unmarked: Set<String> = [
        "baking", "black", "dark", "green", "light", "red", "sauce", "white", "yellow",
    ]

    /// The icons a step's words point at, taken from the recipe's own lists so a step never
    /// shows something the recipe does not carry. Ingredients come first, then tools.
    public static func icons(
        forText text: String,
        ingredients: [Ingredient],
        tools: [Tool],
        limit: Int = 6
    ) -> [String] {
        let words = Set(terms(in: text))
        let written = text.lowercased()
        let ingredientIcons = ingredients.filter { entry in
            matches(words, in: written, name: entry.item, icon: entry.icon)
        }
        let toolIcons = tools.filter { tool in
            matches(words, in: written, name: tool.name, icon: tool.icon)
        }
        let icons = ingredientIcons.map(\.icon) + toolIcons.map(\.icon)
        return Array(NSOrderedSet(array: icons).compactMap { $0 as? String }.prefix(limit))
    }

    /// An entry is in the step when the step names it, or names the icon it carries. A multi-word
    /// name such as "garlic chives" must match all of its significant words so "garlic" alone does
    /// not add the chives icon.
    private static func matches(_ words: Set<String>, in text: String, name: String, icon: String) -> Bool {
        var names = [name]
        if let asset = IconCatalog.iconName(for: icon) {
            names.append(IconCatalog.displayName(for: asset))
        }
        if names.contains(where: { runsTogether($0) && text.contains($0.lowercased()) }) { return true }
        return names.contains { candidate in
            let parts = terms(in: candidate).filter { !unmarked.contains($0) }
            return !parts.isEmpty && parts.allSatisfy(words.contains)
        }
    }

    /// Whether some text names an ingredient or tool by the name a recipe lists it under. The
    /// icon is left out of it, so a step that says "pork" is not taken to name the guanciale.
    /// A name of more than one word is only named when every word of it is, so taking out a
    /// rice cooker does not touch every step with rice in it.
    static func mentions(_ name: String, in text: String) -> Bool {
        let written = text.lowercased()
        if runsTogether(name) { return written.contains(name.lowercased()) }
        let words = Set(terms(in: text))
        let parts = terms(in: name)
        return !parts.isEmpty && parts.allSatisfy(words.contains)
    }

    /// True when a name is written without spaces, as Japanese is. Those names are looked for
    /// in the step as written, since there are no words to split them into.
    static func runsTogether(_ name: String) -> Bool {
        !name.isEmpty && !name.contains { $0.isASCII && $0.isLetter }
    }

    /// The words worth matching on: lowercased, singular, and long enough to mean something.
    static func terms(in text: String) -> [String] {
        text.lowercased()
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }
            .joined()
            .split(separator: " ")
            .map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }
            .filter { $0.count > 2 && !ignored.contains($0) }
    }
}

extension Recipe {
    /// The serving count written in `serves`, read the way a time is read: a range keeps its
    /// later figure, so "1 to 2" serves two.
    public static func servings(in serves: String) -> Double? {
        let characters = Array(serves)
        var last: Double?
        var index = 0
        while index < characters.count {
            guard let figure = figure(in: characters, from: index) else {
                index += 1
                continue
            }
            last = figure.value
            index = figure.end
        }
        return last.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Every ingredient amount multiplied, for when a recipe is written up or down a size.
    public mutating func scaleAmounts(by factor: Double) {
        func scale(_ list: [Ingredient]?) -> [Ingredient]? {
            list?.map { entry in
                var entry = entry
                entry.amount = Recipe.scaled(entry.amount, by: factor)
                return entry
            }
        }
        ingredients.supermarket = scale(ingredients.supermarket)
        ingredients.general = scale(ingredients.general)
        ingredients.optional = scale(ingredients.optional)
    }

    /// One written amount multiplied: "200 g" doubles to "400 g", "1/2 tsp" to "1 tsp". Every
    /// figure in the text is scaled, so "2 to 3 tbsp" keeps both ends of its range, and the
    /// units it is written with are left as they stand.
    public static func scaled(_ amount: String, by factor: Double) -> String {
        guard factor > 0, abs(factor - 1) > 0.0001 else { return amount }
        let characters = Array(amount)
        var result = ""
        var index = 0
        while index < characters.count {
            guard let figure = figure(in: characters, from: index) else {
                result.append(characters[index])
                index += 1
                continue
            }
            result.append(format(figure.value * factor))
            index = figure.end
        }
        return result
    }

    /// The figure written at `start` and where it ends, or nil when none starts there. A figure
    /// is a whole number or a decimal, a fraction such as "1/2", "½", or "3分の1", the two
    /// together as "1 1/2", or a kanji count such as "二個". Full width figures read the same.
    static func figure(in characters: [Character], from start: Int) -> (value: Double, end: Int)? {
        var index = start

        func character(_ position: Int) -> Character? {
            characters.indices.contains(position) ? halfWidth(characters[position]) : nil
        }

        func isDigit(_ position: Int) -> Bool {
            character(position).map { $0.isASCII && $0.isNumber } ?? false
        }

        func digits() -> Double? {
            var text = ""
            while let next = character(index) {
                if isDigit(index) {
                    text.append(next)
                } else if next == ".", !text.isEmpty, !text.contains("."), isDigit(index + 1) {
                    text.append(next)
                } else if next == ",", !text.isEmpty, !text.contains("."),
                          (1...3).allSatisfy({ isDigit(index + $0) }), !isDigit(index + 4) {
                    // A thousands comma, as in "1,000 ml".
                } else {
                    break
                }
                index += 1
            }
            return Double(text)
        }

        func denominator() -> Double? {
            guard character(index) == "/" || character(index) == "\u{2044}" else { return nil }
            index += 1
            return digits().flatMap { $0 > 0 ? $0 : nil }
        }

        func sign(_ position: Int) -> Double? {
            guard let value = character(position)?.unicodeScalars.first?.properties.numericValue,
                  value > 0, value < 1 else { return nil }
            return value
        }

        if let value = sign(start) { return (value, start + 1) }
        if let count = kanjiCount(in: characters, from: start) { return count }
        guard let value = digits() else { return nil }
        let end = index
        if let below = denominator() { return (value / below, index) }
        if value > 0, character(end) == "分", character(end + 1) == "の" {
            index = end + 2
            if let above = digits() { return (above / value, index) }
        }
        let next = character(end) == " " ? end + 1 : end
        if let part = sign(next) { return (value + part, next + 1) }
        if next > end {
            index = next
            if let above = digits(), let below = denominator() { return (value + above / below, index) }
        }
        return (value, end)
    }

    private static func halfWidth(_ character: Character) -> Character {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return character }
        switch scalar.value {
        case 0xFF01...0xFF5E: return Unicode.Scalar(scalar.value - 0xFEE0).map(Character.init) ?? character
        case 0x3000: return " "
        default: return character
        }
    }

    /// A kanji numeral only counts something beside a counter or a spoon. In "一口大" or "千切り"
    /// it is part of a word.
    private static func kanjiCount(in characters: [Character], from start: Int) -> (value: Double, end: Int)? {
        guard kanjiFigures[characters[start]] != nil,
              start == 0 || kanjiFigures[characters[start - 1]] == nil else { return nil }
        let end = characters[start...].firstIndex { kanjiFigures[$0] == nil } ?? characters.count
        let before = String(characters[..<start].suffix(3))
        let after = String(characters[end...].prefix(3).map(halfWidth))
        let isCount = ["さじ", "匙", "カップ"].contains(where: before.hasSuffix)
            || counters.contains(where: after.hasPrefix) && !after.hasPrefix("つ切")
        guard isCount, let value = kanjiValue(String(characters[start..<end])) else { return nil }
        return (Double(value), end)
    }

    private static let counters = [
        "つ", "個", "コ", "本", "枚", "片", "かけ", "切れ", "束", "把", "株", "玉", "房", "粒", "滴", "節", "丁",
        "匹", "尾", "杯", "合", "缶", "袋", "箱", "瓶", "パック", "カップ", "握り", "掴み", "人", "名", "時間",
        "グラム", "リットル", "g", "ml", "cc",
    ]

    private static let kanjiFigures: [Character: Int] = [
        "一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10, "百": 100,
    ]

    /// A number written in kanji, such as "十二" or "二十", or nil when it is not one number.
    static func kanjiValue(_ text: String) -> Int? {
        var total = 0
        var digit: Int?
        for character in text {
            guard let figure = kanjiFigures[character] else { return nil }
            if figure >= 10 {
                total += (digit ?? 1) * figure
                digit = nil
            } else if digit == nil {
                digit = figure
            } else {
                return nil
            }
        }
        return total + (digit ?? 0)
    }

    /// A scaled figure written back out: whole where it lands on one, and cut to two places
    /// where it does not, so a third of a teaspoon does not run to six decimals.
    private static func format(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if abs(rounded.rounded() - rounded) < 0.001 {
            return String(Int(rounded.rounded()))
        }
        return rounded.formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX"))
        )
    }
}
