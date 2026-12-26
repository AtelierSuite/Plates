import Foundation
import Testing
@testable import CulinaryIntelligence

@MainActor
@Suite(.serialized)
struct RecipeAgentTests {
    @Test func claudeAgentBodyAndStreamAccumulator() throws {
        let messages: [AgentMessage] = [
            .user("Make mapo tofu"),
            .assistant(
                text: "Checking pantry.",
                toolCalls: [
                    AgentToolCall(id: "call_1", name: "read_pantry", arguments: "{}"),
                    AgentToolCall(id: "call_2", name: "search_library", arguments: #"{"query":"tofu"}"#),
                ],
                thinking: [
                    .thinking(text: "Need pantry first.", signature: "sig_1"),
                    .redacted(data: "opaque"),
                ]
            ),
            .toolResult(callID: "call_1", name: "read_pantry", content: #"{"empty":true}"#, isError: false),
            .toolResult(callID: "call_2", name: "search_library", content: #"{"titles":[]}"#, isError: false),
        ]
        let data = ClaudeCloud.agentBody(
            .write,
            system: "System",
            messages: messages,
            tools: RecipeAgentTools.definitions,
            maximumTokens: 1000
        )
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["model"] as? String == "claude-opus-5-6")
        let encodedMessages = try #require(body["messages"] as? [[String: Any]])
        // Consecutive tool results are grouped into one user message.
        #expect(encodedMessages.count == 3)
        let assistantBlocks = try #require(encodedMessages[1]["content"] as? [[String: Any]])
        #expect(assistantBlocks.count == 5)
        #expect(assistantBlocks[0]["type"] as? String == "thinking")
        #expect(assistantBlocks[0]["thinking"] as? String == "Need pantry first.")
        #expect(assistantBlocks[0]["signature"] as? String == "sig_1")
        #expect(assistantBlocks[1]["type"] as? String == "redacted_thinking")
        #expect(assistantBlocks[1]["data"] as? String == "opaque")
        #expect(assistantBlocks[2]["type"] as? String == "text")
        #expect(encodedMessages[2]["role"] as? String == "user")
        let resultBlocks = try #require(encodedMessages[2]["content"] as? [[String: Any]])
        #expect(resultBlocks.count == 2)
        #expect(resultBlocks[0]["tool_use_id"] as? String == "call_1")
        #expect(resultBlocks[1]["tool_use_id"] as? String == "call_2")

        var accumulator = ClaudeCloud.AgentAccumulator()
        try accumulator.consume(event: #"{"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":"","signature":""}}"#)
        try accumulator.consume(event: #"{"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Check pantry"}}"#)
        try accumulator.consume(event: #"{"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"sig_abc"}}"#)
        try accumulator.consume(event: #"{"type":"content_block_start","index":1,"content_block":{"type":"redacted_thinking","data":"enc_xyz"}}"#)
        try accumulator.consume(event: #"{"type":"content_block_delta","index":2,"delta":{"type":"text_delta","text":"Let me check."}}"#)
        try accumulator.consume(event: #"{"type":"content_block_start","index":3,"content_block":{"type":"tool_use","id":"tu_1","name":"read_pantry"}}"#)
        try accumulator.consume(event: #"{"type":"content_block_delta","index":3,"delta":{"type":"input_json_delta","partial_json":"{}"}}"#)
        try accumulator.consume(event: #"{"type":"message_delta","delta":{"stop_reason":"tool_use"}}"#)
        let reply = accumulator.reply
        #expect(reply.thinking == [
            .thinking(text: "Check pantry", signature: "sig_abc"),
            .redacted(data: "enc_xyz"),
        ])
        #expect(reply.text == "Let me check.")
        #expect(reply.toolCalls == [AgentToolCall(id: "tu_1", name: "read_pantry", arguments: "{}")])
    }

    @Test func openAIAgentBodyAndStreamAccumulator() throws {
        let messages: [AgentMessage] = [
            .user("Make pasta"),
            .assistant(text: "", toolCalls: [
                AgentToolCall(id: "fc_1", name: "read_pantry", arguments: "{}"),
            ]),
            .toolResult(callID: "fc_1", name: "read_pantry", content: #"{"empty":true}"#, isError: false),
        ]
        let data = OpenAICloud.agentBody(
            system: "System",
            messages: messages,
            tools: RecipeAgentTools.definitions,
            maximumTokens: 1000
        )
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let input = try #require(body["input"] as? [[String: Any]])
        #expect(input.count == 3)
        #expect(input[1]["type"] as? String == "function_call")
        #expect(input[2]["type"] as? String == "function_call_output")
        #expect(input[2]["call_id"] as? String == "fc_1")

        var accumulator = OpenAICloud.AgentAccumulator()
        try accumulator.consume(event: #"{"type":"response.output_item.added","item":{"id":"item_1","type":"function_call","call_id":"call_9","name":"lookup_icons","arguments":""}}"#)
        try accumulator.consume(event: #"{"type":"response.function_call_arguments.delta","item_id":"item_1","delta":"{\"ingredients\":[\"garlic\"]}"}"#)
        try accumulator.consume(event: #"{"type":"response.output_item.done","item":{"id":"item_1","type":"function_call","call_id":"call_9","name":"lookup_icons","arguments":"{\"ingredients\":[\"garlic\"]}"}}"#)
        let reply = accumulator.reply
        #expect(reply.toolCalls == [AgentToolCall(id: "call_9", name: "lookup_icons", arguments: #"{"ingredients":["garlic"]}"#)])
    }

    @Test func validateRecipeFlagsLongStepsAndTooManyTimers() throws {
        let payload = AgentRecipePayload(
            title: "Garlic Fried Rice",
            time: "20 min",
            serves: "2",
            ingredients: [
                .init(item: "cooked rice", section: "pantry", icon: "rice", amount: "2 cups", note: nil),
                .init(item: "garlic", section: "fresh", icon: "garlic", amount: "3 cloves", note: nil),
                .init(item: "egg", section: "fresh", icon: "egg", amount: "2", note: nil),
            ],
            tools: [
                .init(name: "Wok", icon: "wok", required: true, note: nil),
            ],
            steps: [
                .init(title: "Giant prep", points: [
                    "Sentence one.", "Sentence two.", "Sentence three.",
                    "Sentence four.", "Sentence five.", "Sentence six.",
                ]),
                .init(title: "Cook with many waits", points: [
                    "Heat oil for 1 minute.",
                    "Cook garlic for 2 minutes.",
                    "Fry rice for 4 minutes.",
                    "Rest for 5 minutes.",
                ]),
                .init(title: "Serve", points: ["Spoon into bowls and serve hot."]),
            ],
            troubleshooting: [
                .init(problem: "Rice is mushy", solution: "Use chilled day-old rice."),
                .init(problem: "Garlic tastes bitter", solution: "Lower the heat before adding garlic."),
            ]
        )
        let (issues, _) = RecipeAgentTools.validate(payload, request: GenerationRequest(description: "garlic fried rice"))
        #expect(issues.contains { $0.contains("6 sentences") })
        #expect(issues.contains { $0.contains("4 timers") })
    }

    @Test func agentSelfRepairsAndStaysWarmForRevision() async throws {
        let validJSON = Self.sampleRecipeJSON(title: "Egg Fried Rice")
        let revisedJSON = Self.sampleRecipeJSON(title: "Spicy Egg Fried Rice")
        let mock = MockKeyedWriter(replies: [
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "t1", name: "read_pantry", arguments: "{}"),
            ]),
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "t2", name: "validate_recipe", arguments: validJSON),
            ]),
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "t3", name: "submit_recipe", arguments: validJSON),
            ]),
            // Turn 4 (revision): submit revised recipe in same session
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "t4", name: "submit_recipe", arguments: revisedJSON),
            ]),
        ])

        let agent = RecipeAgent(writer: mock)
        var statuses: [String] = []
        var latestThread: [AgentThreadItem] = []
        let result = try await agent.start(
            request: GenerationRequest(description: "egg fried rice"),
            context: KitchenContext(pantryIngredients: ["egg", "rice"], pantryTools: ["wok"], libraryTitles: ["Miso Soup"]),
            allowIdeas: true,
            onProgress: { progress in
                if let status = progress.status { statuses.append(status) }
            },
            onThread: { items in
                latestThread = items
            }
        )

        guard case let .recipe(recipe) = result else {
            Issue.record("Expected recipe outcome")
            return
        }
        #expect(recipe.title == "Egg Fried Rice")
        #expect(recipe.dish != nil)
        #expect(agent.hasSession)
        #expect(!statuses.isEmpty)
        // Thread contains: user prompt, read_pantry, validate_recipe, submit_recipe, and recipe card.
        #expect(latestThread.count == 5)
        if case let .user(text) = latestThread[0].kind { #expect(text == "egg fried rice") } else { Issue.record("Expected user item first") }
        if case let .tool(tool) = latestThread[1].kind { #expect(tool.name == "read_pantry" && tool.status == .done && !tool.detail.isEmpty) } else { Issue.record("Expected pantry tool item") }
        if case let .recipe(card) = latestThread[4].kind { #expect(card.title == "Egg Fried Rice") } else { Issue.record("Expected recipe card last") }

        let revised = try await agent.revise("make it spicy", onProgress: { _ in }, onThread: { latestThread = $0 })
        #expect(revised.title == "Spicy Egg Fried Rice")
        #expect(mock.calls.count == 4)
        // Follow-up appended user revision, submit_recipe tool, and updated recipe card.
        #expect(latestThread.count == 8)
    }

    @Test func revisionAnsweredInProseIsNotTheOldRecipe() async throws {
        let mock = MockKeyedWriter(replies: [
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "t1", name: "submit_recipe", arguments: Self.sampleRecipeJSON(title: "Egg Fried Rice")),
            ]),
        ] + Array(repeating: AgentReply(text: "It is spicy already.", toolCalls: []), count: 20))
        let agent = RecipeAgent(writer: mock)
        _ = try await agent.start(
            request: GenerationRequest(description: "egg fried rice"),
            context: KitchenContext(),
            allowIdeas: false
        ) { _ in }
        await #expect(throws: (any Error).self) {
            try await agent.revise("make it spicy") { _ in }
        }
    }

    @Test func claudeIsNotSentAnEmptyAssistantTurn() throws {
        let data = ClaudeCloud.agentBody(
            .write,
            system: "System",
            messages: [
                .user("A"),
                .assistant(text: "\n", toolCalls: [], thinking: [.thinking(text: "Hm", signature: "s")]),
                .user("B"),
            ],
            tools: [],
            maximumTokens: 1000
        )
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.map { $0["role"] as? String } == ["user", "user"])
    }

    @Test func agentOffersIdeasAndContinuesOnSelection() async throws {
        let ideasJSON = """
        {
          "ideas": [
            {"title": "Egg Fried Rice", "summary": "Fast wok rice in 15 minutes.", "englishTitle": "Egg Fried Rice", "englishSummary": "Fast wok rice in 15 minutes."},
            {"title": "Garlic Noodles", "summary": "Chewy noodles tossed in garlic oil in 15 minutes.", "englishTitle": "Garlic Noodles", "englishSummary": "Chewy noodles tossed in garlic oil in 15 minutes."}
          ]
        }
        """
        let recipeJSON = Self.sampleRecipeJSON(title: "Egg Fried Rice")
        let mock = MockKeyedWriter(replies: [
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "i1", name: "offer_ideas", arguments: ideasJSON),
            ]),
            AgentReply(text: "", toolCalls: [
                AgentToolCall(id: "s1", name: "submit_recipe", arguments: recipeJSON),
            ]),
        ])

        let agent = RecipeAgent(writer: mock)
        let first = try await agent.start(
            request: GenerationRequest(description: "something quick"),
            context: KitchenContext(),
            allowIdeas: true
        ) { _ in }
        guard case let .ideas(ideas) = first else {
            Issue.record("Expected ideas outcome")
            return
        }
        #expect(ideas.count == 2)
        let recipe = try await agent.selectIdea(ideas[0]) { _ in }
        #expect(recipe.title == "Egg Fried Rice")
    }

    @Test func iconResolutionAndStepMatchingAvoidFalsePositives() {
        #expect(IconCatalog.resolveIngredient("", itemName: "Ice") != "allspice")
        let ingredients = [
            Ingredient(item: "garlic", icon: "img/ingredients/garlic.svg", amount: "4 cloves"),
            Ingredient(item: "garlic chives", icon: "img/ingredients/nira.svg", amount: "1 bunch"),
        ]
        let icons = Step.icons(
            forText: "Cook the garlic in hot oil for 30 seconds.",
            ingredients: ingredients,
            tools: []
        )
        #expect(icons.contains("img/ingredients/garlic.svg"))
        #expect(!icons.contains("img/ingredients/nira.svg"))
    }

    private static func sampleRecipeJSON(title: String) -> String {
        """
        {
          "title": "\(title)",
          "time": "15 min",
          "serves": "2",
          "ingredients": [
            {"item": "cooked rice", "section": "pantry", "icon": "rice", "amount": "300 g"},
            {"item": "eggs", "section": "fresh", "icon": "egg", "amount": "2"},
            {"item": "oil", "section": "pantry", "icon": "oil", "amount": "1 tbsp"}
          ],
          "tools": [
            {"name": "Wok", "icon": "wok", "required": true}
          ],
          "steps": [
            {"title": "Beat eggs", "points": ["Beat the eggs in a small bowl."]},
            {"title": "Scramble eggs", "points": ["Heat oil in the wok over high heat.", "Scramble the eggs for 1 minute."]},
            {"title": "Fry rice", "points": ["Add the rice and toss for 3 minutes until hot.", "Serve right away."]}
          ],
          "troubleshooting": [
            {"problem": "Rice clumps together", "solution": "Break up cold rice with your fingers before cooking."},
            {"problem": "Eggs stick to the wok", "solution": "Heat the wok until smoking before adding oil."}
          ]
        }
        """
    }
}

@MainActor
private final class MockKeyedWriter: KeyedWriter {
    var isConfigured: Bool { true }
    var unconfiguredReason: LocalizedStringResource { "" }
    private var replies: [AgentReply]
    private(set) var calls: [[AgentMessage]] = []

    init(replies: [AgentReply]) {
        self.replies = replies
    }

    func stream(
        _ role: WriterRole,
        system: String,
        example: (ask: String, answer: String)?,
        prompt: String,
        maximumTokens: Int,
        schema: [String: Any]?
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { $0.finish() }
    }

    func turn(
        _ role: WriterRole,
        system: String,
        messages: [AgentMessage],
        tools: [AgentToolDefinition],
        maximumTokens: Int
    ) async throws -> AgentReply {
        calls.append(messages)
        guard !replies.isEmpty else { throw CloudError.noResponse }
        return replies.removeFirst()
    }
}
