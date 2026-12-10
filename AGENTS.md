# Plates

A single-view iOS recipe manager. Recipes are JSON files that follow the schema used by the
One-Pan Food site in `../Recipes`, one file per recipe, stored either in the app's Documents
folder or in iCloud Drive depending on what the user picks in the ellipsis menu.

## Layout

- `Apple/`: the iOS app, its widget extension, and the `CulinaryIntelligence` package.
- `Cloud/`: Plates, the Cloudflare Worker the app talks to.
- `Kitchen/`: Plates Kitchen, a Mac app for screening models and exporting requests.

## Code rules

- No file headers. Swift files start at the first `import`, with no leading comment block
  naming the file, the project, or the author.
- Never use em-dashes anywhere: not in user-facing copy, code comments, commit messages, or
  this file. Use a period, comma, or colon instead.
- All user-facing text ships in English (US) and Japanese. A new key is written in both.
- The app is a single view. Do not add a `TabView`. Menu items and settings live in the top
  trailing ellipsis menu.
- Everything that is not a view goes in the `CulinaryIntelligence` package. What the app uses
  is `public`, and public types need hand written `public` initializers.
- The package never imports ActivityKit. Progress goes out through `RunObserver`.
- The widget extension carries no strings. The app localizes everything before it goes into
  the activity state.

## Copy style rules

- Write plainly, like a good cookbook. No breathless adjectives, no "it's not X, it's Y"
  constructions, no rule-of-three padding.
- Write ranges with the word "to", never a dash.

## Recipe files

- Files are written by hand in `RecipeJSON`, not `JSONEncoder`, which does not keep key order.
  Property order is the key order on disk, so keep the properties and `Recipe.json` matching the
  site's schema and each other.
- Sample recipes are written out once per language, in `en-US.lproj` and `ja.lproj`, under the
  same file name and the same `id`, so switching languages does not add a second copy.
- The samples are ten Singaporean home dishes, written by Claude in its generation eval and not
  yet marked as tried. Mark one tried only once someone has cooked it.

## Plates

The Worker lives in `Cloud/` and keeps every daily limit. The app only shows what it is told is
left.

- In `Cloud/`, write no comments in code unless one explains a hack or workaround, and keep the
  code simple.

- `PlatesAddress.url` is empty in the repository. `Apple/ci_scripts/ci_pre_xcodebuild.sh` writes
  Xcode Cloud's `PLATES_CLOUD_URL` into it. For a local build against the Worker, run the script
  with `PLATES_CLOUD_URL` and `CI_PRIMARY_REPOSITORY_PATH` set, and do not commit the result.
- App Attest does not run in Simulator, so a debug build there sends unsigned requests to
  `http://localhost:8787`, or to `PLATES_CLOUD_URL` when it is set. Run `npm run dev` in
  `Cloud/` with `SKIP_APP_ATTEST=true` in its `.dev.vars`.

## Generation eval

`GenerationEvalTests` in the package's tests runs the fixed requests in `EvalRequests` through
`RecipeGenerator.generate` and writes what each run did to JSON: whether a section was sorted
from the whole text, how many lines were lost or added between Gemma's text and the recipe,
and, once their hooks on `GenerationTrace` are filled, the draft checks and the cut-off. It
only runs with `PLATES_EVAL=1`. The command is in the test's comment.

- It is an eval: it sends every request to Gemma and Apple Intelligence. Measure a generation
  change against a baseline from it, in both languages.
- Keep the requests real, as a cook would type them. Change the set only with a new baseline.
- The local Worker needs its daily limits set high enough for every run, such as
  `WRITE_DAILY_LIMIT=500` and `TOPPINGS_DAILY_LIMIT=500` in the environment of `npm run dev`.

## Claude

A cook can pick Claude as the writer in the Recipe Model page and run it on their own Anthropic
key. While Claude writes, every pass goes to Claude instead of Plates and Apple
Intelligence, and `ClaudeRole` picks the model: Opus 5.5 writes, edits, and draws icons, Sonnet
5.5 offers ideas, plans a request, and reads a shared page, and Haiku 5.5 picks an idea, says what
shows on a dish, sorts lines, and translates. Every role runs at medium effort.

- `ModelPasses` sends a pass to Claude with its `@Generable` schema as JSON Schema in
  `output_config.format`, and reads the answer back through `GeneratedContent(json:)`.
- The lessons below came from Gemma and the on-device model. They hold for Claude until its own
  evals say otherwise.
- Sorting a step, Haiku gave 2 of 154 steps a title and an empty text, and a step with no text
  is dropped. The pass is asked again, and a step still empty is kept as it was written.
- Held to the picks, Opus wrote a soup when asked for fried bee hoon with no oil among them,
  and said so at the top of the recipe.

## GPT 6.1 Sol

GPT is built but not offered: `WriterProvider.offered` leaves it out of the Recipe Model
page, and `WriterProvider.current` reads a stored GPT choice as Plates, until it has run
against OpenAI and its own evals. Once offered, a cook can pick GPT instead and run it on their
own OpenAI key. It takes every role Claude
takes, through `KeyedWriter`, so picking, the dish icon questions, drawing, and the passes are
asked of both the same way. Each client only sends a request and reads its stream.

- `OpenAICloud` calls the Responses API with `gpt-6.1-sol` for every role, at medium effort, with
  `store` off and no `temperature` or `top_p`. `max_output_tokens` counts reasoning, so each
  request gets 25,000 on top of its answer's limit, as OpenAI's reasoning guide asks.
- A pass's schema goes in `text.format` as strict JSON Schema when every property is required,
  and loose when one is not, since strict mode will not take an optional property.
- It has not run against OpenAI yet. The client is held to OpenAI's documentation by
  `OpenAICloudTests`, and the lessons above, from Gemma, Apple Intelligence, and Claude, hold
  for it until its own generation and edit evals say otherwise.

## Siri

`Apple/Plates/Intents` holds the App Intents. They stay in the app, since they read and write
`RecipeStore.shared` and `Pantry`. What they work out, such as which recipes carry an
ingredient, is in the package's `RecipeFinder`.

- `RecipeEntity` is indexed in Spotlight with its ingredients and tags as keywords, so Siri
  finds recipes by what is in them. `RecipeIndex` writes the whole library once a launch and
  on a storage switch, and after that only the recipes a load finds changed or gone.
- The deployment target stays at iOS 27.0. The intents take Siri's tool trait through
  `@available(iOS 27.3, *) extension …: ToolIntent {}`, which is what `@AppIntent(.tool)` adds,
  so they still run below 27.3. `RecipeDraft` (`@AppEntity(.generable)`) and its save intent
  exist only on 27.3. Import Recipe is left out of the tools, since Siri seldom has a file to
  hand it, and stays a Shortcuts action.
- Siri picks a tool by its title, description, and parameter descriptions, so write those
  for the model, in both languages.
- Every intent asks for the phone to be unlocked (`.requiresAuthentication`), since each reads
  or changes the cook's library or Reminders. Cooking mode keeps the screen awake, so reading
  steps while cooking still works.
- Skills live in `Apple/Plates/Skills.skillsbundle/Skills/<name>/SKILL.md`, with only `name` and
  `description` in the frontmatter. Check one with `appintentsskillsprocessor --skillsbundle`.
  Skills only run on a device, not in Simulator.

## Model lessons

Gemma writes on Cloudflare and Apple Intelligence sorts on the device. Each rule below came out
of the evals, so do not undo one without running them again.

- Gemma is always given English, read through `String(culinaryEnglish:)`, and a non-ASCII
  request is put into English first. The model before it read "卵チャーハン" as egg curry.
  The Japanese values on those keys are never sent.
- Read in code whatever code can read: sections, time, servings, units, icons, and whether a
  line is optional. A model read "1 hour 20 minutes" as two hours and got half a cup wrong.
- Sort one line per session. Given a whole list, the on-device model dropped lines, merged
  steps, and padded from the troubleshooting.
- Every sorting pass has a response token limit. One ran past seven thousand tokens and was
  reported as a request too large for the device.
- Sorting passes are not given the house style. They turned its cooking rules into steps.
- When a line names a catalog ingredient, hand the pass the catalog's name, or "frozen peas"
  comes back as green peppers.
- Asked whether the picks can make a dish, the model said yes to a tomato pasta with no pasta.
  The starch is checked against the picks in code.
- Neither a generation nor an edit has a read through at the end. In a generation it rewrote
  whole lists, dropping, duplicating, and inventing lines. In an edit it met no more requests
  than going without, and undid swaps, scaled a recipe twice, and wrote its reasoning into steps.
- An edit changes one line per pass. Asked to write a list back with one change, the model
  dropped lines, moved them between sections, and lost their notes. Lines are dropped and
  serving counts scaled in code.
- A serving count written in the request ("6人分", "8 servings") is read in code. Asked for
  "6人分にしてください", the plan filed it as a troubleshooting note, or rewrote three notes, a
  step title, and the time. A request that gives a count and nothing else is never planned by
  the model.
- The edit plan points at lines by label (I3, T1, S2, N4), and the label decides the list.
  Numbered from 1 per list, it filed a step change as an ingredient change.
- The edit plan sees step titles only, so code follows a swap or a removal into every step,
  note, and title that names it, and checks the result. Left to the plan, a swap changed the
  shopping list and none of the method.
- The edit plan files changes under the wrong target, such as a shorter soak as a serving
  count. Code moves a change that names nothing on its line to the step it belongs in.
- Never inline the catalog into a `@Generable` schema. The on-device window is 4,096 tokens,
  and an `.anyOf` over every ingredient name overruns it on its own.
- Keep passes small enough that Private Cloud Compute stays a fallback for
  `contextSizeExceeded`, not the usual path.
- Asked whether a picture of a dish shows a recipe, the on-device model said yes to a lasagna
  soup, a pizza toast, and pancake mix muffins, and still said yes after writing that a Thai curry
  was not a Japanese curry. It sorts the recipe into a fixed list of forms instead, and code checks
  the form against the icon. Its cuisine was wrong one time in four, so little depends on it.
  It is only asked when the title does not end with the dish: on real recipes it called chicken
  enchiladas tacos and a kimchi jjigae a noodle soup, both of which the title already settled.
- Clef-flash, on Workers AI, says whether a seasoning, aromatic, or optional line can be seen on
  the served dish, one question per line, and a line under 0.35 is left off the icon. It scores
  lower than Jev, the model before it: on the old sample recipes, now the edit eval's fixtures, 0.35 kept Jev's 0.6 calls on 70 of
  75 lines, and 0.6 kept 63. The title and the last step only decide when the Worker cannot be
  reached.

## Edit eval

`EditEvalTests` in the package's tests runs the fixed requests in `EditEvalRequests` through the
real `RecipeAskEditor` on the recipes in `Apple/CulinaryIntelligence/Tests/Fixtures/SampleRecipes`,
the samples the app shipped before the Singaporean ones, and writes what each run did to JSON: the plan,
whether every check on the request passed, and which lines changed that the request did not call
for. It only runs with `PLATES_EVAL=1`, in Simulator, with no Worker. The command is in the test's
comment.

- It is an eval: it sends every request to Apple Intelligence. Measure an editing change against
  a baseline from it, in both languages, before and after.
- Run it with `-testLanguage ja -testRegion JP` for the Japanese requests, so the package reads
  its Japanese catalog and the fixtures' `ja.lproj` recipes.
- Keep the requests real, as a cook would ask. Change the set only with a new baseline.
  `EditEvalHarnessTests` fails a check the sample already passes, since it measures nothing.

## Icons

- Asset catalog items are Pascal cased, including the SVG inside: `SpringOnion.imageset/SpringOnion.svg`.
  Recipe files stay kebab cased, as the site's schema is.
- Copy an SVG in with explicit `width` and `height` on the root element, or the asset catalog
  will not take it.
- Adding an icon means adding its `Ingredient.Name.` or `Tool.Name.` key in both languages, by
  hand, with `extractionState` set to `manual`.
- Every icon, dish parts included, follows the Fluent style in `Apple/Assets/IconStyle/STYLE.md`.
  Check what you draw against the real thing first, and look at it rendered on light and dark
  before you finish.

### Drawn by Claude

When Claude or GPT 6.1 Sol writes on the cook's own key, it draws each new recipe's dish as an
SVG to the signature dish rules, and on Redraw. `DishDrawing` checks the SVG in code and renders it to
`<id>.png` beside the recipe's `<id>.json`, which older builds ignore. The drawing stands in for
the dish made from parts and for a signature icon alike. Samples are not drawn on the device: each one ships with the drawing
Opus made of it in the drawing eval, in `Apple/Plates/SampleRecipes/Drawings`, copied in beside
the sample.

### Dish icons

The parts, `Apple/Plates/Dishes.xcassets`, and the package's `Resources/DishParts.json` are all written
from `Apple/Assets/DishIcons/Parts`. Do not edit the outputs.

- Parts are drawn in flat colours. `export.py` shades them as it writes them, so do not add
  gradients to `catalog.py` or `draw.py` by hand.
- Work in `Apple/Assets/DishIcons`: `python3 preview.py` while drawing, then `python3 export.py`,
  `python3 qa.py`, `python3 layout.py` and `swift contrast.swift`. `STYLE.md` has the details.
- Only the PNGs from `qa.py` and `layout.py` are committed. Delete the SVGs they leave behind.

### Signature dish icons

Well known dishes have a hand drawn icon in `Apple/Plates/SignatureDishes.xcassets`, shown instead of the
dish made from parts when a recipe makes the dish. `SignatureDishes.json` in the package lists, for
each one, the English and Japanese titles it answers to and the forms of food its icon can stand
for.

- A title that ends with a dish's title is that dish, leaving out what follows "with" and titles
  ruled out by a dish's `unless` words. On 160 real recipes from recipe sites, in both
  languages, this was right for all but one, so the model is not asked.
- A title with a dish's title elsewhere in it ("Korean Beef Bulgogi Rice Bowls", "Lasagna Soup")
  goes to Apple Intelligence, which sorts the recipe into a form and a cuisine once. A candidate
  is drawn when the form is one of its `forms`. Only a dish whose form is shared with dishes that
  look different lists `cuisines`, with `signs`, catalog ingredients that settle it.
- The decision is kept on the recipe's dish with the title it was made for. `RecipeStore` decides
  every recipe that needs it after a load, so a renamed recipe is decided again.
- Evaluate a change on real recipes copied from recipe sites, not titles written to trip it up.
  Invented decoys such as "Ramen Burger" made the title rule look far worse than it is.
- A new dish needs its titles in both languages, its forms, and an icon named
  `DishSignature<PascalId>`, drawn to the "Signature dish icons" section of
  `Apple/Assets/IconStyle/STYLE.md`.
- Check the full set with `python3 Apple/Assets/SignatureDishes/sheet.py /tmp/sheet.png all`.

## Localization

English (US) is the source language and Japanese the second. Japanese copy follows the same
plain style, written in です・ます.

- Package code reads its own catalog through `String(culinary:)` and
  `LocalizedStringResource(culinary:)`, never `String(localized:)`, which would look in the
  app's. A key both a view and the package use is kept in both catalogs.
- Keys are dot notated and Pascal cased by segment, from broad to narrow:
  `Recipe.Detail.Ingredients.Supermarket`. Never write the English text as the key.
- Formatted strings use `String(format: String(localized: "Key"), ...)` with positional
  specifiers such as `%1$@`.
- Recipe data is not localized. Show it with `Text(verbatim:)`.
- Everything a model is given is a key, down to the comma a list is joined with. Only the
  `@Generable` schema descriptions stay in English.

## Commit rules

- Single line only. No body, no trailers, no attribution or co-author lines.
- Keep it short (under about 60 characters) and in the imperative mood: "Add recipe detail
  view", not "Added" or "Adds".
- No prefixes like `feat:`/`fix:`, no emoji, no issue references.
- Commit whenever a major change is complete, rather than batching unrelated work.
