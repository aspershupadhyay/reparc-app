"""Writes foods.js for the prototype from the app's own food list."""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
src = json.load(open(os.path.join(HERE, "../../../app/assets/foods/foods.json")))["foods"]
# name in the app -> short name, drawing, extra drawing data
PICK = [
    ("Roti / chapati", "Roti", "roti"), ("Rice, plain (chawal)", "Rice", "rice"), ("Dal (tadka / plain)", "Dal", "bowl:#D9A23A:#B4481E"),
    ("Rajma (kidney bean curry)", "Rajma", "bowl:#8E3B26:#5E2116"), ("Chole (chickpea curry)", "Chole", "bowl:#B5702E:#E2B36B"),
    ("Khichdi (rice with lentils)", "Khichdi", "bowl:#E0B84C:#F3DE9B"), ("Sambar", "Sambar", "bowl:#C2662A:#7F9A3C"),
    ("Palak paneer", "Palak paneer", "bowl:#4F7238:#F4EFE2"), ("Mixed veg curry", "Mixed veg", "bowl:#C98A3A:#6E9A46"),
    ("Curd (dahi), whole milk", "Curd", "bowl:#FBFAF5:#ECE8DC"), ("Greek yogurt, plain, non-fat", "Greek yogurt", "bowl:#FBFAF5:#7C4A8A"),
    ("Paneer", "Paneer", "cubes:#F6F0DF:#DDD2B4"), ("Tofu, firm", "Tofu", "cubes:#F1E9D6:#D6C9A8"), ("Idli", "Idli", "idli"), ("Dosa, plain", "Dosa", "dosa"),
    ("Poha", "Poha", "bowl:#E9C64B:#5F8F3E"), ("Oats, dry", "Oats", "bowl:#E3D2AE:#A67B45"), ("Whole-wheat bread", "Bread", "bread"),
    ("Pasta, cooked", "Pasta", "pasta"), ("Egg, hard-boiled", "Boiled egg", "egg"), ("Egg bhurji / omelette, with oil", "Omelette", "omelette"),
    ("Chicken breast, roasted", "Chicken breast", "chicken"), ("Salmon, cooked", "Salmon", "salmon"), ("Chicken curry", "Chicken curry", "bowl:#A64A22:#D98A4E"),
    ("Broccoli, boiled", "Broccoli", "broccoli"), ("Cucumber, raw", "Cucumber", "cucumber"), ("Avocado", "Avocado", "avocado"), ("Potato, baked with skin", "Potato", "potato"),
    ("Banana", "Banana", "banana"), ("Apple, with skin", "Apple", "apple"), ("Orange", "Orange", "orange"), ("Blueberries", "Blueberries", "berries"),
    ("Almonds", "Almonds", "nuts"), ("Milk, whole", "Milk", "glass:#FBFAF6"), ("Soy milk, unsweetened", "Soy milk", "glass:#EFE3C8"),
    ("Chai with milk, no sugar", "Chai", "glass:#B9794A"), ("Whey protein powder", "Whey shake", "glass:#D9BFA0"), ("Soy protein powder", "Soy protein shake", "glass:#D8C6A2"),
    ("Hummus", "Hummus", "bowl:#D9BE8C:#A6562B"), ("Edamame, cooked", "Edamame", "bowl:#7FA64A:#A9C973"),
]
by = {f["name"]: f for f in src}
out = []
for name, short, art in PICK:
    f = by[name]
    p = f["per100g"]
    unit = f["portion"] if isinstance(f.get("portion"), str) else None
    if not unit and f.get("portions"):
        q = f["portions"][0]
        unit = q.get("name") or q.get("label")
    out.append([short, art, f["diet"], f.get("portionG") or f["portions"][0].get("g"), unit, *[p.get(k) for k in ("kcal", "protein", "carbs", "fat", "fiber")], f["id"]])
with open(os.path.join(HERE, "foods.js"), "w") as o:
    o.write("// Made by build_foods.py from app/assets/foods/foods.json (USDA, public domain, and marked recipe estimates).\n")
    o.write("// name, drawing, diet, grams in one portion, portion, then for 100 g: kcal, protein, carbs, fat, fibre; app id\n")
    o.write("const FOODS = [\n" + ",\n".join("  " + json.dumps(r, ensure_ascii=False) for r in out) + ",\n];\n")
