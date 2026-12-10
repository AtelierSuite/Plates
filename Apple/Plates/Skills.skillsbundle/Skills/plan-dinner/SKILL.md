---
name: plan-dinner
description: Pick a recipe from the cook's Plates library for a meal, using what they have or what they name, and put what is missing on their shopping list in Reminders. Also for the same asks in Japanese, such as 今夜の献立を決めて, 今あるもので何が作れる, 足りない材料を買い物リストに入れて.
---

# Plan a meal from Plates

Use this when the cook asks what to cook, what they can make with what they have, or asks to
plan dinner and shop for it. Only suggest recipes that are in their Plates library. Do not make
up a recipe unless they ask for a new one.

## Find candidates

1. If the cook names ingredients ("leeks and chicken"), call Find Recipes with each ingredient
   as its own entry in Ingredients.
2. If they say "what I have", "what's in the fridge", or similar, call Find Recipes with Use
   Inventory turned on. Add any ingredients they also named.
3. If they want something fast, set Tag to 30 minutes or less. If they want no meat or fish, set
   Tag to No meat or fish. If they want something they have made before, set Tag to Tried.
4. If nothing matches, say so plainly and offer to search with fewer ingredients or without the
   tag. Do not invent a match.

Recipes come back with the best match first. The answer says what the first recipe still needs.

## Choose

- If the cook asked you to choose, take the first recipe and say why in one sentence, such as
  that it uses both ingredients they named or needs the fewest others.
- Otherwise read out up to three names with their times and ask which one they want.
- For more than one meal, such as "plan dinners for this week", pick different recipes and avoid
  repeating a main ingredient on back to back days where you can.

## Shop for it

1. Call Get Ingredients with Only Missing turned on to hear what the inventory is missing. If
   the cook is cooking for a different number of people than the recipe serves, pass Servings
   so the amounts match. This does not change the saved recipe.
2. If nothing is missing, tell them they have everything and stop.
3. Before adding anything, read the missing items back and ask whether to add them. Then call
   Add Ingredients to Reminders with Only Missing turned on, and the same Servings you passed to
   Get Ingredients, so the amounts on the list match the ones you read out. Pass List only when
   the cook named a list, such as Groceries.
4. For several recipes, add each one's missing items. Do not add the same item twice in one go.

## Afterwards

Offer to open the recipe with Open Recipe. If they want to start cooking now, the cook-hands-free
skill covers reading the steps.

## In Japanese

The tools and their settings are shown in the cook's language. In Japanese, Find Recipes is
レシピを探す, Use Inventory is 在庫を使う, Tag is タグ, Get Ingredients is 材料を調べる, Only
Missing is 足りないものだけ, Servings is 人数, Add Ingredients to Reminders is
材料をリマインダーに追加, List is リスト, and Open Recipe is レシピを開く.

Write plainly and briefly. Say amounts as the recipe writes them. Use "to" for ranges, never a
dash.
