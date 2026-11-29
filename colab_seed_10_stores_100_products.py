# ==============================================================================
# EcoWise Bulk Seed Script (Run as a single cell in Google Colab)
# Seeds:
#   - 10 Eco-Friendly Pakistani Stores (6 Physical + 4 Online)
#   - 100 Distinct Household Products across all 9 categories & 17 product types
#   - Dynamic Eco-Score calculation using EcoScoreCalculator weights
#   - Real product/store photos uploaded to your Supabase Storage buckets
#   - MiniLM (all-MiniLM-L6-v2) pgvector embeddings generated for all 100 products
#
# Prerequisites:
#   1. Run `supabase_product_type_migration.sql` in Supabase SQL Editor first.
#   2. Colab Secrets must have SUPABASE_URL and SUPABASE_KEY (service_role key).
# ==============================================================================

import io
import os
import re
import time
import requests
from PIL import Image, ImageDraw
from google.colab import userdata
from sentence_transformers import SentenceTransformer
from supabase import create_client

SUPABASE_URL = userdata.get("SUPABASE_URL")
SUPABASE_KEY = userdata.get("SUPABASE_KEY")

supabase = create_client(SUPABASE_URL, SUPABASE_KEY)
model = SentenceTransformer("sentence-transformers/all-MiniLM-L6-v2")

# ------------------------------------------------------------------------------
# Exact EcoScoreCalculator formula from lib/core/utils/eco_score.dart
# ------------------------------------------------------------------------------
MATERIAL_SCORES = {
    "Bamboo / wood": 90,
    "Recycled material": 95,
    "Organic natural material": 95,
    "Glass": 85,
    "Stainless steel": 85,
    "Conventional plastic": 30,
    "Recycled plastic": 70,
    "Mixed materials": 60,
}
REUSABLE_SCORES = {"Yes": 100, "No": 0, "Unknown": 50}
RECYCLABLE_SCORES = {"Yes": 100, "Depends": 60, "No": 0, "Unknown": 50}
PACKAGING_SCORES = {"Low": 100, "Medium": 60, "High": 20, "Unknown": 50}
CERTIFICATION_SCORES = {
    "Certified organic/sustainable": 100,
    "Not certified": 50,
    "Explicitly conventional/non-organic": 0,
    "Unknown": 50,
}


def calculate_eco_score(material: str, reusable: str, recyclable: str, packaging: str, certification: str) -> int:
    values = [
        MATERIAL_SCORES[material],
        REUSABLE_SCORES[reusable],
        RECYCLABLE_SCORES[recyclable],
        PACKAGING_SCORES[packaging],
        CERTIFICATION_SCORES[certification],
    ]
    return round(sum(values) / len(values))


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


# ------------------------------------------------------------------------------
# Image helper: fetches open-license photos via Openverse -> uploads to Supabase
# Storage (so URLs live permanently on your bucket), with clean PIL fallback.
# ------------------------------------------------------------------------------
_IMAGE_CACHE: dict[str, list[bytes]] = {}
_QUERY_BY_PRODUCT_TYPE = {
    "Toothbrushes": "bamboo toothbrush",
    "Oral & Dental Care": "natural dental care zero waste",
    "Straws": "reusable drinking straws",
    "Cups & Mugs": "ceramic coffee mug cup",
    "Bottles & Flasks": "stainless steel water bottle",
    "Cutlery & Spoons": "wooden cutlery spoon fork",
    "Plates & Bowls": "wooden bowl plate eco tableware",
    "Food Containers": "glass food storage container",
    "Storage & Organizers": "woven storage basket organizer",
    "Reusable Bags": "cotton canvas tote bag",
    "Soaps & Skincare": "natural handmade soap bar",
    "Razors & Grooming": "safety razor bamboo grooming",
    "Cleaners & Sprays": "eco cleaning spray bottle",
    "Dishwashing": "wooden dish brush sponge",
    "Laundry Care": "wool dryer balls eco laundry",
    "Apparel & Textiles": "organic cotton kitchen towel",
    "Paper & Packaging": "kraft paper bag packaging box",
    "Other": "sustainable eco friendly home",
}


def _make_placeholder_image(label: str, subtitle: str) -> bytes:
    img = Image.new("RGB", (600, 600), color=(231, 244, 236))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle([(30, 30), (570, 570)], radius=36, fill=(255, 255, 255), outline=(27, 122, 67), width=4)
    draw.rounded_rectangle([(60, 210), (540, 390)], radius=24, fill=(27, 122, 67))
    draw.text((85, 265), label[:34], fill=(255, 255, 255))
    draw.text((85, 315), subtitle[:42], fill=(215, 242, 224))
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return buf.getvalue()


def _fetch_openverse_pool(query: str) -> list[bytes]:
    if query in _IMAGE_CACHE:
        return _IMAGE_CACHE[query]
    images: list[bytes] = []
    try:
        resp = requests.get(
            "https://api.openverse.org/v1/images/",
            params={"q": query, "page_size": 10, "mature": "false"},
            headers={"User-Agent": "EcoWiseSeeder/1.0"},
            timeout=10,
        )
        if resp.status_code == 200:
            for item in resp.json().get("results", []):
                img_url = item.get("thumbnail") or item.get("url")
                if not img_url:
                    continue
                try:
                    r = requests.get(img_url, headers={"User-Agent": "EcoWiseSeeder/1.0"}, timeout=8)
                    ctype = r.headers.get("Content-Type", "")
                    if r.status_code == 200 and ctype.startswith("image/") and 2048 < len(r.content) < 3_000_000:
                        # Convert cleanly to JPEG so Flutter Image.network decodes consistently
                        pil_img = Image.open(io.BytesIO(r.content)).convert("RGB")
                        pil_img.thumbnail((800, 800))
                        out = io.BytesIO()
                        pil_img.save(out, format="JPEG", quality=85)
                        images.append(out.getvalue())
                        if len(images) >= 6:
                            break
                except Exception:
                    continue
        time.sleep(0.25)
    except Exception:
        pass
    _IMAGE_CACHE[query] = images
    return images


def upload_seed_image(bucket: str, key: str, query: str, fallback_title: str, fallback_sub: str, index: int = 0) -> str:
    pool = _fetch_openverse_pool(query)
    if pool:
        data = pool[index % len(pool)]
        filename = f"seed/{key}.jpg"
        content_type = "image/jpeg"
    else:
        data = _make_placeholder_image(fallback_title, fallback_sub)
        filename = f"seed/{key}.png"
        content_type = "image/png"

    supabase.storage.from_(bucket).upload(
        path=filename,
        file=data,
        file_options={"content-type": content_type, "upsert": "true"},
    )
    return supabase.storage.from_(bucket).get_public_url(filename)


# ------------------------------------------------------------------------------
# 10 Recommended Pakistani Stores (6 Physical + 4 Online)
# Matches Eco_Friendly_Household_Vendors sheet
# ------------------------------------------------------------------------------
STORES = [
    {
        "name": "Green Upshot",
        "store_type": "physical",
        "address": "15 MM Alam Road, Block C2, Gulberg III, Lahore, Pakistan",
        "latitude": 31.5112,
        "longitude": 74.3511,
        "phone": None,
        "website": "https://greenupshot.co",
        "opening_hours": "10:00 AM - 9:00 PM",
        "description": "Sustainable lifestyle brand in Pakistan offering bamboo toothbrushes, bamboo cutlery travel sets, glass tumblers, and steel bottles.",
        "img_query": "eco friendly zero waste shop",
    },
    {
        "name": "Nashonuma",
        "store_type": "physical",
        "address": "The Enterprise Building, Thokar Niaz Baig, Lahore, Pakistan",
        "latitude": 31.4847,
        "longitude": 74.2421,
        "phone": "+92 313 4912044",
        "website": "https://www.nashonuma.com",
        "opening_hours": "9:30 AM - 7:30 PM",
        "description": "Pioneering Pakistani eco store offering bamboo toothbrushes, dental floss, birchwood cutlery, and sustainable home essentials.",
        "img_query": "bamboo wood eco store shelf",
    },
    {
        "name": "ERB Eco Reusable Bags",
        "store_type": "physical",
        "address": "Saddar Packaging & Textile Market, Karachi, Pakistan",
        "latitude": 24.8556,
        "longitude": 67.0226,
        "phone": None,
        "website": "https://ecobags.pk",
        "opening_hours": "10:00 AM - 8:00 PM",
        "description": "Reusable cotton tote bags, washable canvas grocery bags, and organic produce bags built to replace single-use plastic carriers.",
        "img_query": "cotton canvas tote bags shop",
    },
    {
        "name": "Target Traders",
        "store_type": "physical",
        "address": "Small Industrial Estate, Sialkot, Punjab, Pakistan",
        "latitude": 32.4945,
        "longitude": 74.5229,
        "phone": None,
        "website": "https://targetraderpk.com",
        "opening_hours": "9:00 AM - 7:00 PM",
        "description": "Household manufacturer supplying storage baskets, glass pantry jars, modular kitchen organizers, and durable home utilities.",
        "img_query": "home storage baskets store",
    },
    {
        "name": "SV Bazaar",
        "store_type": "physical",
        "address": "Gulshan-e-Iqbal Block 13-D, Karachi, Pakistan",
        "latitude": 24.9180,
        "longitude": 67.0971,
        "phone": None,
        "website": "https://svbazaar.pk",
        "opening_hours": "10:00 AM - 9:00 PM",
        "description": "Pakistani household retail hub featuring biodegradable bagasse tableware, eco packaging, and zero-waste dining supplies.",
        "img_query": "biodegradable tableware shop",
    },
    {
        "name": "Green Home Solutions Pakistan",
        "store_type": "physical",
        "address": "Model Town Link Road, Lahore, Pakistan",
        "latitude": 31.4826,
        "longitude": 74.3239,
        "phone": None,
        "website": "https://greenhomes.pk",
        "opening_hours": "9:00 AM - 8:00 PM",
        "description": "Sustainable household solutions including refillable glass sprays, wool dryer balls, bamboo dishware, and natural textiles.",
        "img_query": "sustainable household products store",
    },
    {
        "name": "WBM Home",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": None,
        "website": "https://wbm.com.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "WBM Home & WBM Mart Pakistan offering plant-based eco cleaners, laundry detergents, natural soaps, and household essentials.",
        "img_query": "natural cleaning household essentials",
    },
    {
        "name": "Central Mart",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": None,
        "website": "https://cybermart.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "Online marketplace in Pakistan for kitchen organizers, lunch containers, ceramic mugs, and sustainable home accessories.",
        "img_query": "modern kitchen organization",
    },
    {
        "name": "VSmart.pk",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": None,
        "website": "https://vmart.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "Online distribution store featuring vacuum-insulated stainless steel bottles, flasks, beverage mugs, and kitchen storage.",
        "img_query": "stainless steel bottles drinkware",
    },
    {
        "name": "EcoPak Pakistan",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": None,
        "website": "https://ecopakonline.com",
        "opening_hours": "Mon - Sat · 9:00 AM - 7:00 PM",
        "description": "Pakistan eco-packaging store supplying compostable paper coffee cups, paper straws, birchwood cutlery, and kraft boxes.",
        "img_query": "kraft paper packaging cups",
    },
]

# ------------------------------------------------------------------------------
# 100 Distinct Products (10 per store = 100 total)
# Tuple format:
#   (store_name, name, brand, category, product_type, price_pkr,
#    material, reusable, recyclable, packaging, certification, description)
# ------------------------------------------------------------------------------
PRODUCTS = [
    # ==================== 1. Green Upshot (10) ====================
    ("Green Upshot", "Green Upshot Adult Bamboo Toothbrush", "Green Upshot", "Personal Care", "Toothbrushes", 350,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable Moso bamboo handle toothbrush with soft BPA-free bristles packed in kraft cardboard."),
    ("Green Upshot", "Green Upshot Charcoal Bamboo Toothbrush Pack", "Green Upshot", "Personal Care", "Toothbrushes", 650,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Set of two charcoal-infused bamboo toothbrushes with compostable zero-plastic packaging."),
    ("Green Upshot", "Standard Nylon Plastic Toothbrush", "Generic Care", "Personal Care", "Toothbrushes", 180,
     "Conventional plastic", "Yes", "No", "High", "Explicitly conventional/non-organic",
     "Conventional petroleum-plastic toothbrush sealed inside a non-recyclable blister card."),
    ("Green Upshot", "Bamboo Travel Cutlery Roll Set", "Green Upshot", "Kitchen Accessories", "Cutlery & Spoons", 1250,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Portable reusable bamboo fork, spoon, butter knife, and canvas travel pouch for office or trips."),
    ("Green Upshot", "Disposable Plastic Party Spoons (50 Pack)", "QuickServe", "Dining", "Cutlery & Spoons", 220,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use polystyrene plastic spoons wrapped in polyethylene sleeve."),
    ("Green Upshot", "Glass Tumbler Bottle with Bamboo Lid & Straw", "Green Upshot", "Kitchen Accessories", "Cups & Mugs", 1850,
     "Glass", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Borosilicate glass iced-coffee cup featuring a natural bamboo lid and matching reusable straw."),
    ("Green Upshot", "Insulated Stainless Steel Sipper Bottle 750ml", "Green Upshot", "Kitchen Accessories", "Bottles & Flasks", 2400,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Double-wall food-grade steel bottle that keeps water cold all day without plastic liners."),
    ("Green Upshot", "Stainless Steel Straw Kit with Cleaning Brush", "Green Upshot", "Kitchen Accessories", "Straws", 780,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Four straight and bent reusable metal drinking straws in a cotton drawstring pouch."),
    ("Green Upshot", "Bamboo Travel Soap Case", "Green Upshot", "Personal Care", "Soaps & Skincare", 720,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Natural carved bamboo draining soap dish and travel case for solid shampoo and soap bars."),
    ("Green Upshot", "Seed-Paper Eco Stationery & Desk Pouch", "Green Upshot", "Home & Living", "Other", 950,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Recycled cotton-paper notebook paired with a cork card sleeve in zero-plastic wrapping."),

    # ==================== 2. Nashonuma (10) ====================
    ("Nashonuma", "Nashonuma Soft Bristle Bamboo Toothbrush", "Nashonuma", "Personal Care", "Toothbrushes", 320,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Plastic-free ergonomic bamboo handle toothbrush packaged in recycled unbleached paper."),
    ("Nashonuma", "Kids Mini Bamboo Toothbrush", "Nashonuma", "Personal Care", "Toothbrushes", 290,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Child-sized biodegradable bamboo toothbrush with gentle rounded bristles."),
    ("Nashonuma", "Biodegradable Corn-Silk Dental Floss", "Nashonuma", "Personal Care", "Oral & Dental Care", 680,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Compostable mint dental floss housed inside a refillable glass dispenser bottle."),
    ("Nashonuma", "Plastic Floss Picks Bag (100 Count)", "DailyClean", "Personal Care", "Oral & Dental Care", 340,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use molded virgin plastic dental floss picks in non-recyclable zip pouch."),
    ("Nashonuma", "Birchwood Spoon & Fork Set (25 Pack)", "Nashonuma", "Dining", "Cutlery & Spoons", 520,
     "Bamboo / wood", "No", "Yes", "Low", "Certified organic/sustainable",
     "Smooth chemical-free birchwood cutlery ideal for events and plastic-free catering."),
    ("Nashonuma", "Natural Neem Wood Detangling Comb", "Nashonuma", "Personal Care", "Razors & Grooming", 490,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Handcrafted organic neem wood wide-tooth comb finished with cold-pressed oils."),
    ("Nashonuma", "Natural Plant Loofah Bath Scrubber", "Nashonuma", "Personal Care", "Soaps & Skincare", 420,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Zero-waste sun-dried gourd plant exfoliating body sponge that composts cleanly."),
    ("Nashonuma", "Compostable Bamboo Straw Pack (6 Straws)", "Nashonuma", "Kitchen Accessories", "Straws", 550,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Washable whole-cane bamboo drinking straws with natural sisal cleaning brush."),
    ("Nashonuma", "Unbleached Kraft Stand-Up Food Pouches", "Nashonuma", "Storage", "Paper & Packaging", 890,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Recyclable brown kraft dry-pantry pouches crafted from sustainably sourced paper fibers."),
    ("Nashonuma", "Wooden Beard & Grooming Brush", "Nashonuma", "Personal Care", "Razors & Grooming", 1150,
     "Bamboo / wood", "Yes", "Yes", "Low", "Not certified",
     "Beechwood handle grooming brush fitted with firm plant tampico bristles."),

    # ==================== 3. ERB Eco Reusable Bags (10) ====================
    ("ERB Eco Reusable Bags", "Organic Cotton Grocery Tote Bag", "ERB Bags", "Shopping", "Reusable Bags", 590,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Sturdy washable organic cotton tote built for heavy weekly supermarket runs."),
    ("ERB Eco Reusable Bags", "Heavyweight Canvas Shopper Bag", "ERB Bags", "Shopping", "Reusable Bags", 850,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "12oz unbleached cotton canvas shopping bag with reinforced stitched shoulder handles."),
    ("ERB Eco Reusable Bags", "Reusable Cotton Mesh Produce Bags (5 Pack)", "ERB Bags", "Shopping", "Reusable Bags", 980,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Breathable drawstring cotton net bags for zero-plastic fruit and vegetable shopping."),
    ("ERB Eco Reusable Bags", "Recycled PET Foldable Grocery Tote", "ERB Bags", "Shopping", "Reusable Bags", 480,
     "Recycled plastic", "Yes", "Yes", "Low", "Not certified",
     "Compact fold-up shopping carrier woven from 100% post-consumer recycled PET bottles."),
    ("ERB Eco Reusable Bags", "Jute Farmers Market Carryall", "ERB Bags", "Shopping", "Reusable Bags", 1120,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Natural burlap jute grocery bag with laminated starch inner lining for easy wiping."),
    ("ERB Eco Reusable Bags", "Single-Use Polythene Shopper Roll", "MetroWrap", "Shopping", "Reusable Bags", 190,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Disposable thin LDPE polythene supermarket carry bags."),
    ("ERB Eco Reusable Bags", "Organic Cotton Bread & Roti Storage Sack", "ERB Bags", "Storage", "Food Containers", 640,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Washable unbleached cotton drawstring bread bag keeping baked goods fresh plastic-free."),
    ("ERB Eco Reusable Bags", "Recycled Canvas Everyday Work Tote", "ERB Bags", "Fashion", "Reusable Bags", 1650,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Minimalist reusable everyday carry tote cut from upcycled garment mill cotton canvas."),
    ("ERB Eco Reusable Bags", "Washable Canvas Insulated Lunch Bag", "ERB Bags", "Shopping", "Food Containers", 1450,
     "Organic natural material", "Yes", "Depends", "Low", "Not certified",
     "Reusable zippered cotton canvas lunch carrier with food-safe aluminum foil lining."),
    ("ERB Eco Reusable Bags", "Cotton Laundry Hamper Liner Bag", "ERB Bags", "Laundry", "Reusable Bags", 920,
     "Organic natural material", "Yes", "Yes", "Low", "Not certified",
     "Breathable unbleached cotton drawstring laundry sack replacing plastic wash baskets."),

    # ==================== 4. Target Traders (10) ====================
    ("Target Traders", "Handwoven Seagrass Storage Basket", "Target Traders", "Storage", "Storage & Organizers", 1950,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hand-braided natural seagrass basket for living room throws, toys, and pantry storage."),
    ("Target Traders", "Bamboo Kitchen Drawer Organizer Tray", "Target Traders", "Storage", "Storage & Organizers", 2150,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Expandable 6-slot bamboo cutlery and utensil drawer divider with zero plastic."),
    ("Target Traders", "Borosilicate Glass Jar Set (3 Pack)", "Target Traders", "Storage", "Food Containers", 1750,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Airtight pantry storage jars made from clear recyclable glass with smooth bamboo lids."),
    ("Target Traders", "Plastic Countertop Drawer Bin", "BasicHome", "Storage", "Storage & Organizers", 420,
     "Conventional plastic", "Yes", "Depends", "Medium", "Not certified",
     "Molded virgin polypropylene utility storage tray wrapped in shrink-film plastic."),
    ("Target Traders", "Recycled Felt Desk Caddy Organizer", "Target Traders", "Home & Living", "Storage & Organizers", 1280,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Lightweight collapsible home and desk caddy crafted from recycled post-consumer fibers."),
    ("Target Traders", "Modular Pantry Bamboo Shelf Rack", "Target Traders", "Kitchen Accessories", "Storage & Organizers", 2300,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Stackable bamboo spice and bottle countertop organizer built for zero-waste kitchens."),
    ("Target Traders", "Stainless Steel Lunch Tiffin 3-Tier", "Target Traders", "Kitchen Accessories", "Food Containers", 2650,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Leak-resistant BPA-free 304 stainless steel meal container with locking steel clasps."),
    ("Target Traders", "Disposable Clear Plastic Food Tubs (10 Pack)", "PackEasy", "Storage", "Food Containers", 360,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Thin single-use plastic takeaway storage tubs with snap lids."),
    ("Target Traders", "Recycled Wood Under-Sink Caddy", "Target Traders", "Home & Living", "Storage & Organizers", 1600,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Durable reclaimed pine utility carryall for storing glass cleaning bottles."),
    ("Target Traders", "Glass Olive Oil & Vinegar Dispenser", "Target Traders", "Kitchen Accessories", "Bottles & Flasks", 980,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Refillable amber UV-protected glass kitchen bottle with stainless steel pour spout."),

    # ==================== 5. SV Bazaar (10) ====================
    ("SV Bazaar", "Sugarcane Bagasse Dinner Plates (50 Pack)", "SV Eco", "Dining", "Plates & Bowls", 890,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Oil-resistant heavy-duty compostable plates pressed from natural sugarcane fiber."),
    ("SV Bazaar", "Compostable Bagasse Soup Bowls (50 Pack)", "SV Eco", "Dining", "Plates & Bowls", 790,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Backyard-compostable unbleached plant-fiber bowls built for hot meals."),
    ("SV Bazaar", "Foam Thermocol Disposable Plates (50 Pack)", "PartyPak", "Dining", "Plates & Bowls", 260,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Expanded polystyrene foam dinner plates wrapped in non-recyclable plastic wrap."),
    ("SV Bazaar", "Natural Bamboo Salad Serving Bowl", "SV Eco", "Dining", "Plates & Bowls", 1650,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Smooth hand-finished bamboo wood family salad bowl finished with food-safe beeswax."),
    ("SV Bazaar", "Reusable Palm-Leaf Party Trays (12 Pack)", "SV Eco", "Dining", "Plates & Bowls", 1180,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Heat-pressed fallen areca palm leaf platters with zero chemical binders or coatings."),
    ("SV Bazaar", "Biodegradable Parchment Food Wraps", "SV Eco", "Kitchen Accessories", "Paper & Packaging", 540,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Unbleached chlorine-free compostable baking and sandwich wrap paper roll."),
    ("SV Bazaar", "Stainless Steel Serving Spoon Set", "SV Eco", "Dining", "Cutlery & Spoons", 1420,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Heavy-gauge forged stainless steel serving spoons crafted to last for decades."),
    ("SV Bazaar", "Unbleached Cotton Produce Apron", "SV Eco", "Fashion", "Apparel & Textiles", 1350,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Breathable natural cotton kitchen apron with deep dual utility pockets."),
    ("SV Bazaar", "Recycled Fiber Kitchen Scrub Sponges (4 Pack)", "SV Eco", "Cleaning", "Dishwashing", 460,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Plant-cellulose and coconut-husk non-scratch kitchen scrubbing pads."),
    ("SV Bazaar", "Synthetic Nylon Scouring Sponges (4 Pack)", "SparkleQuick", "Cleaning", "Dishwashing", 240,
     "Conventional plastic", "Yes", "No", "High", "Explicitly conventional/non-organic",
     "Conventional petroleum-foam kitchen sponges releasing synthetic microfibers."),

    # ==================== 6. Green Home Solutions Pakistan (10) ====================
    ("Green Home Solutions Pakistan", "New Zealand Wool Laundry Dryer Balls (6 Pack)", "Green Home", "Laundry", "Laundry Care", 1450,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Reusable chemical-free felted wool balls that naturally soften laundry and cut drying time."),
    ("Green Home Solutions Pakistan", "Synthetic Fragrance Dryer Sheets (80 Count)", "FreshSpin", "Laundry", "Laundry Care", 680,
     "Mixed materials", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use polyester fabric softener sheets coated in synthetic fragrance chemicals."),
    ("Green Home Solutions Pakistan", "Refillable Amber Glass Spray Bottle 500ml", "Green Home", "Cleaning", "Cleaners & Sprays", 750,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Thick UV-safe glass trigger spray bottle designed for homemade or concentrated cleaners."),
    ("Green Home Solutions Pakistan", "Bamboo Dishwashing Handle Brush + Refill Head", "Green Home", "Cleaning", "Dishwashing", 620,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Ergonomic bamboo pot scrub brush with natural sisal bristles and replaceable head."),
    ("Green Home Solutions Pakistan", "Solid Castile Dishwashing Block Soap", "Green Home", "Cleaning", "Dishwashing", 540,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Concentrated olive-and-coconut oil dish soap bar eliminating plastic detergent bottles."),
    ("Green Home Solutions Pakistan", "Organic Linen Reusable Kitchen Towels (3 Pack)", "Green Home", "Home & Living", "Apparel & Textiles", 1180,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Lint-free washable organic cotton-linen tea towels replacing disposable paper towels."),
    ("Green Home Solutions Pakistan", "Stainless Steel Double-Edge Safety Razor", "Green Home", "Personal Care", "Razors & Grooming", 2250,
     "Stainless steel", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Zero-plastic chrome-free solid steel razor built for lifelong clean shaving."),
    ("Green Home Solutions Pakistan", "Plastic Disposable Twin-Blade Razors (5 Pack)", "QuickShave", "Personal Care", "Razors & Grooming", 390,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Mixed plastic and glued-blade disposable razors in PVC blister clamshell."),
    ("Green Home Solutions Pakistan", "Airtight Glass Pantry Jar with Acacia Lid", "Green Home", "Storage", "Food Containers", 1190,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Thick clear glass dry-goods canister sealed with a sustainably harvested acacia lid."),
    ("Green Home Solutions Pakistan", "Handwoven Cotton Woven Sofa Throw", "Green Home", "Home & Living", "Apparel & Textiles", 3250,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "GOTS-certified organic unbleached loom-woven cotton throw blanket."),

    # ==================== 7. WBM Home (10) ====================
    ("WBM Home", "WBM Home Plant-Based Multi-Surface Cleaner", "WBM Home", "Cleaning", "Cleaners & Sprays", 890,
     "Recycled plastic", "Yes", "Yes", "Medium", "Certified organic/sustainable",
     "Biodegradable citrus-derived all-purpose cleaner bottled in 100% recycled PCR plastic."),
    ("WBM Home", "WBM Home Eco Glass & Mirror Spray", "WBM Home", "Cleaning", "Cleaners & Sprays", 760,
     "Recycled plastic", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Ammonia-free streak-free natural window cleaner with plant surfactants."),
    ("WBM Home", "Heavy Chemical Bleach Surface Cleaner", "BrightChem", "Cleaning", "Cleaners & Sprays", 450,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Harsh chlorine-based spray cleaner in non-recycled virgin HDPE plastic."),
    ("WBM Home", "WBM Home Bio-Enzymatic Laundry Liquid", "WBM Home", "Laundry", "Laundry Care", 1590,
     "Recycled plastic", "No", "Yes", "Medium", "Certified organic/sustainable",
     "Phosphate-free plant-based liquid laundry wash gentle on skin and greywater."),
    ("WBM Home", "Conventional Optical-Brightener Detergent", "UltraSuds", "Laundry", "Laundry Care", 950,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Synthetic petrochemical laundry liquid packaged in thick virgin plastic jug."),
    ("WBM Home", "WBM Himalayan Pink Salt Natural Hand Wash", "WBM Home", "Personal Care", "Soaps & Skincare", 840,
     "Recycled plastic", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Sulfate-free natural mineral hand soap formulated with pure essential oils."),
    ("WBM Home", "WBM Lavender Botanical Bar Soap (2 Pack)", "WBM Home", "Personal Care", "Soaps & Skincare", 690,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Cold-process botanical soap bars wrapped in plastic-free FSC paper cartons."),
    ("WBM Home", "WBM Plant-Derived Dishwashing Liquid", "WBM Home", "Cleaning", "Dishwashing", 720,
     "Recycled plastic", "No", "Yes", "Medium", "Certified organic/sustainable",
     "Biodegradable grease-cutting dish gel free from synthetic dyes and parabens."),
    ("WBM Home", "WBM Reusable Microfiber & Bamboo Cleaning Cloths", "WBM Home", "Cleaning", "Apparel & Textiles", 640,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Washable high-absorbency kitchen and surface cloths woven with recycled fibers."),
    ("WBM Home", "WBM Bamboo Handle Window Squeegee", "WBM Home", "Cleaning", "Cleaners & Sprays", 1120,
     "Bamboo / wood", "Yes", "Yes", "Low", "Not certified",
     "Natural rubber blade and smooth bamboo grip glass cleaner built for long-term reuse."),

    # ==================== 8. Central Mart (10) ====================
    ("Central Mart", "Ceramic Matte Everyday Coffee Mug", "Central Mart", "Dining", "Cups & Mugs", 920,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Kiln-fired reusable stoneware coffee mug finished with lead-free mineral glaze."),
    ("Central Mart", "Reusable Bamboo Fiber Coffee Mug with Lid", "Central Mart", "Kitchen Accessories", "Cups & Mugs", 1150,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Lightweight travel coffee mug crafted from compressed organic bamboo husks."),
    ("Central Mart", "Disposable Plastic Vending Coffee Cups (50 Pack)", "CupQuick", "Dining", "Cups & Mugs", 290,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Thin single-use white polystyrene hot beverage cups."),
    ("Central Mart", "Glass Meal Prep Bento Boxes (3 Pack)", "Central Mart", "Kitchen Accessories", "Food Containers", 2550,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Oven-safe borosilicate glass food prep containers with airtight bamboo lids."),
    ("Central Mart", "Expandable Bamboo Cutlery Drawer Box", "Central Mart", "Kitchen Accessories", "Storage & Organizers", 2350,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Sustainably harvested bamboo organizer neatly arranging spoons, forks, and knives."),
    ("Central Mart", "Wooden Salad Fork & Spoon Server Pair", "Central Mart", "Kitchen Accessories", "Cutlery & Spoons", 790,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hand-carved Acacia hardwood serving cutlery treated with natural mineral oil."),
    ("Central Mart", "Under-Shelf Steel Kitchen Basket", "Central Mart", "Storage", "Storage & Organizers", 1450,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Rustproof powder-coated stainless steel slide-on pantry shelf organizer."),
    ("Central Mart", "Unbleached Cotton Dish Tea Towels (4 Pack)", "Central Mart", "Kitchen Accessories", "Apparel & Textiles", 880,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Highly absorbent organic herringbone cotton kitchen cloths with hanging loops."),
    ("Central Mart", "Refillable Stainless Soap Dispenser Pump", "Central Mart", "Personal Care", "Soaps & Skincare", 1290,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Corrosion-resistant brushed steel countertop liquid soap pump for bulk refills."),
    ("Central Mart", "Silicone & Bamboo Reusable Straws Set", "Central Mart", "Kitchen Accessories", "Straws", 650,
     "Mixed materials", "Yes", "Depends", "Low", "Not certified",
     "Soft-tip reusable drinking straws stored in a pocket travel capsule."),

    # ==================== 9. VSmart.pk (10) ====================
    ("VSmart.pk", "Double-Wall Vacuum Steel Flask 1000ml", "VSmart", "Kitchen Accessories", "Bottles & Flasks", 3450,
     "Stainless steel", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "BPA-free 18/8 stainless steel insulated flask keeping drinks hot 12h or cold 24h."),
    ("VSmart.pk", "Hammered Pure Copper Hydration Bottle", "VSmart", "Kitchen Accessories", "Bottles & Flasks", 2950,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Reusable pure metal water vessel crafted without internal plastic epoxy coatings."),
    ("VSmart.pk", "Single-Use Bottled Drinking Water Pack", "ClearDrop", "Kitchen Accessories", "Bottles & Flasks", 250,
     "Conventional plastic", "No", "Depends", "High", "Explicitly conventional/non-organic",
     "Pack of six disposable virgin PET plastic water bottles wrapped in shrink film."),
    ("VSmart.pk", "Insulated Steel Travel Coffee Mug 450ml", "VSmart", "Dining", "Cups & Mugs", 2150,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Spill-proof stainless commuter coffee tumbler replacing hundreds of takeaway cups."),
    ("VSmart.pk", "Borosilicate Glass Water Pitcher 1.5L", "VSmart", "Dining", "Bottles & Flasks", 1950,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Recyclable heat-resistant dining table carafe with fitted stainless filter lid."),
    ("VSmart.pk", "Rotating Stainless Steel Spice Jar Carousel", "VSmart", "Kitchen Accessories", "Storage & Organizers", 3200,
     "Mixed materials", "Yes", "Yes", "Low", "Not certified",
     "Sixteen refillable glass spice jars mounted on a stainless steel countertop rack."),
    ("VSmart.pk", "Titanium Reusable Travel Spork & Chopsticks", "VSmart", "Kitchen Accessories", "Cutlery & Spoons", 1650,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Ultralight corrosion-proof metal camping and office utensil kit."),
    ("VSmart.pk", "Telescopic Reusable Metal Drinking Straw", "VSmart", "Kitchen Accessories", "Straws", 580,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Pocket-sized stainless steel keychain straw with collapsible brush."),
    ("VSmart.pk", "Insulated Stainless Food Thermos 600ml", "VSmart", "Kitchen Accessories", "Food Containers", 2850,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Wide-mouth vacuum steel soup and lunch jar keeping meals warm plastic-free."),
    ("VSmart.pk", "Stackable Glass Fridge Storage Containers", "VSmart", "Storage", "Food Containers", 2400,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Set of four recyclable glass fridge crisper boxes eliminating plastic Tupperware."),

    # ==================== 10. EcoPak Pakistan (10) ====================
    ("EcoPak Pakistan", "Compostable Double-Wall Kraft Coffee Cups (50 Pack)", "EcoPak", "Dining", "Cups & Mugs", 980,
     "Recycled material", "No", "Yes", "Low", "Certified organic/sustainable",
     "PLA-lined unbleached kraft hot coffee cups engineered for zero-plastic composting."),
    ("EcoPak Pakistan", "Biodegradable Unbleached Paper Straws (100 Pack)", "EcoPak", "Dining", "Straws", 420,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Three-ply food-grade sturdy kraft paper drinking straws safe for cold beverages."),
    ("EcoPak Pakistan", "Single-Use Colored Plastic Straws (100 Pack)", "SipFast", "Dining", "Straws", 160,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Conventional disposable polypropylene drinking straws sealed in plastic."),
    ("EcoPak Pakistan", "Birchwood Wooden Coffee Stirrers & Spoons", "EcoPak", "Dining", "Cutlery & Spoons", 480,
     "Bamboo / wood", "No", "Yes", "Low", "Certified organic/sustainable",
     "Smooth chemical-free compostable wooden spoons and drink stirrers in bulk paper box."),
    ("EcoPak Pakistan", "Bagasse Compostable Meal Clam-Boxes (25 Pack)", "EcoPak", "Dining", "Food Containers", 1250,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Molded sugarcane pulp takeaway food boxes safe for hot and oily food."),
    ("EcoPak Pakistan", "Plastic Clamshell Takeaway Food Boxes (25 Pack)", "QuickBox", "Dining", "Food Containers", 520,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Conventional petroleum-based disposable plastic food containers."),
    ("EcoPak Pakistan", "Unbleached Kraft Twist-Handle Bags (25 Pack)", "EcoPak", "Shopping", "Reusable Bags", 850,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Thick 100% recycled brown kraft gift and shopping carrier bags."),
    ("EcoPak Pakistan", "Compostable Bagasse Compartment Plates (25 Pack)", "EcoPak", "Dining", "Plates & Bowls", 920,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable 3-compartment sugarcane plates replacing thermocol dinner trays."),
    ("EcoPak Pakistan", "Corrugated Recycled E-Commerce Shipping Boxes (20 Pack)", "EcoPak", "Storage", "Paper & Packaging", 1750,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "100% recycled post-consumer cardboard mailing boxes with recyclable paper tape."),
    ("EcoPak Pakistan", "Brown Recycled Kraft Bakery & Sandwich Boxes", "EcoPak", "Kitchen Accessories", "Paper & Packaging", 1100,
     "Recycled material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Unbleached plastic-window-free kraft pastry and sandwich boxes."),
]


def build_product_text(row: dict) -> str:
    name = (row.get("name") or "").strip()
    category = (row.get("category") or "").strip()
    description = (row.get("description") or "").strip()
    parts = [name]
    if category:
        parts.append(f"Category: {category}")
    if description:
        parts.append(description)
    return ". ".join(p for p in parts if p)


def seed_all():
    print(f"Prepared {len(STORES)} stores and {len(PRODUCTS)} products.")
    assert len(STORES) == 10
    assert len(PRODUCTS) == 100

    # 1. Fetch existing stores to avoid duplicates if re-run
    existing_stores = {
        r["name"]: r["id"]
        for r in (supabase.table("stores").select("id, name").execute().data or [])
    }
    store_ids: dict[str, str] = {}

    for idx, s in enumerate(STORES):
        if s["name"] in existing_stores:
            store_ids[s["name"]] = existing_stores[s["name"]]
            print(f"Store exists, reusing: {s['name']}")
            continue

        img_url = upload_seed_image(
            bucket="store-images",
            key=slugify(s["name"]),
            query=s["img_query"],
            fallback_title=s["name"],
            fallback_sub=s["store_type"].upper(),
            index=idx,
        )
        payload = {
            "name": s["name"],
            "image_url": img_url,
            "store_type": s["store_type"],
            "address": s["address"],
            "latitude": s["latitude"],
            "longitude": s["longitude"],
            "phone": s["phone"],
            "website": s["website"],
            "opening_hours": s["opening_hours"],
            "description": s["description"],
            "is_approved": True,
        }
        row = supabase.table("stores").insert(payload).execute().data[0]
        store_ids[s["name"]] = row["id"]
        print(f"Created store ({s['store_type']}): {s['name']}")

    # 2. Fetch existing products to avoid duplicates if re-run
    existing_products = {
        (r["store_id"], r["name"])
        for r in (supabase.table("products").select("store_id, name").execute().data or [])
    }

    inserted_rows = []
    for idx, item in enumerate(PRODUCTS):
        (
            store_name,
            name,
            brand,
            category,
            product_type,
            price,
            material,
            reusable,
            recyclable,
            packaging,
            certification,
            description,
        ) = item
        store_id = store_ids[store_name]

        if (store_id, name) in existing_products:
            print(f"  Skipping existing product: {name}")
            continue

        eco_score = calculate_eco_score(material, reusable, recyclable, packaging, certification)
        query = _QUERY_BY_PRODUCT_TYPE.get(product_type, "eco friendly product")
        img_url = upload_seed_image(
            bucket="product-images",
            key=f"{slugify(store_name)}_{slugify(name)}",
            query=query,
            fallback_title=name,
            fallback_sub=f"{product_type} · Eco {eco_score}",
            index=idx,
        )

        payload = {
            "store_id": store_id,
            "name": name,
            "brand": brand,
            "category": category,
            "product_type": product_type,
            "description": description,
            "price": price,
            "image_url": img_url,
            "material": material,
            "reusable": reusable,
            "recyclable": recyclable,
            "packaging": packaging,
            "certification": certification,
            "eco_score": eco_score,
        }
        inserted = supabase.table("products").insert(payload).execute().data[0]
        inserted_rows.append(inserted)
        print(f"  [{len(inserted_rows)}/100] Added: {name} | {category} | {product_type} | Eco {eco_score}")

    # 3. Generate & save MiniLM embeddings for any product missing an embedding
    missing_rows = (
        supabase.table("products")
        .select("id, name, category, description")
        .is_("embedding", "null")
        .execute()
        .data
        or []
    )
    if missing_rows:
        print(f"\nGenerating MiniLM embeddings for {len(missing_rows)} product(s)...")
        vectors = model.encode([build_product_text(r) for r in missing_rows], normalize_embeddings=True).tolist()
        for row, vector in zip(missing_rows, vectors):
            supabase.table("products").update({"embedding": vector}).eq("id", row["id"]).execute()
        print("All embeddings saved!")

    print("\nSeed complete!")


if __name__ == "__main__":
    seed_all()
