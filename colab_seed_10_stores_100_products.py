# ==============================================================================
# EcoWise Complete Bulk Seed Script (Run as a single cell in Google Colab)
# Seeds:
#   - 10 Approved Vendor Accounts (unique email + unique password each)
#   - 10 Stores (6 Physical + 4 Online), each owned by its vendor (stores.vendor_id)
#   - 10 Approved vendor_applications rows (visible in Admin -> Vendor Management)
#   - 100 Short-Named Products (strictly 2-3 words max, e.g. "Paper Straws",
#     "Wooden Hair Comb", "Glazed Clay Tawa", "African Shea Butter")
#   - Dynamic Eco-Score calculated from 5 attributes (never hardcoded constants)
#   - Individual product & store images fetched per item & uploaded to Supabase Storage
#   - MiniLM (all-MiniLM-L6-v2) pgvector embeddings generated for all 100 products
#
# Prerequisites:
#   1. Run `supabase_product_type_migration.sql` in Supabase SQL Editor first.
#   2. Colab Secrets must have SUPABASE_URL and SUPABASE_KEY (service_role key).
# ==============================================================================

import io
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
# Image pipeline:
#   1. Wikimedia Commons per exact product/store name (~200 req/min limit)
#   2. Cached Openverse pool per product_type (stays well below 20 req/min limit)
#   3. Clean PIL product card fallback -> all uploaded to your Supabase Storage
# ------------------------------------------------------------------------------
WIKI_HEADERS = {"User-Agent": "EcoWiseAppSeeder/1.0 (https://github.com/ecowise; admin@ecowise.com)"}
OPENVERSE_HEADERS = {"User-Agent": "EcoWiseAppSeeder/1.0"}

_OPENVERSE_POOL: dict[str, list[bytes]] = {}
_USED_WIKI_URLS: set[str] = set()

_QUERY_BY_PRODUCT_TYPE = {
    "Toothbrushes": "bamboo toothbrush",
    "Oral & Dental Care": "dental floss oral care",
    "Straws": "drinking straws",
    "Cups & Mugs": "coffee mug cup",
    "Bottles & Flasks": "water bottle flask",
    "Cutlery & Spoons": "wooden cutlery spoon",
    "Plates & Bowls": "dinner plate bowl",
    "Food Containers": "glass lunch container",
    "Storage & Organizers": "woven storage basket",
    "Reusable Bags": "cotton tote bag",
    "Soaps & Skincare": "natural soap bar",
    "Razors & Grooming": "wooden comb razor",
    "Cleaners & Sprays": "cleaning spray bottle",
    "Dishwashing": "dish brush sponge",
    "Laundry Care": "laundry detergent wool balls",
    "Apparel & Textiles": "cotton towel linen",
    "Paper & Packaging": "kraft paper box packaging",
    "Other": "sustainable eco product",
}


def _download_valid_jpeg(url: str, headers: dict) -> bytes | None:
    try:
        r = requests.get(url, headers=headers, timeout=10)
        ctype = r.headers.get("Content-Type", "").lower()
        if r.status_code == 200 and ctype.startswith("image/") and "svg" not in ctype and 2048 < len(r.content) < 4_000_000:
            pil_img = Image.open(io.BytesIO(r.content)).convert("RGB")
            pil_img.thumbnail((800, 800))
            out = io.BytesIO()
            pil_img.save(out, format="JPEG", quality=85)
            return out.getvalue()
    except Exception:
        pass
    return None


def _fetch_wikimedia_image(search_term: str) -> bytes | None:
    try:
        resp = requests.get(
            "https://commons.wikimedia.org/w/api.php",
            params={
                "action": "query",
                "format": "json",
                "formatversion": "2",
                "generator": "search",
                "gsrnamespace": 6,
                "gsrlimit": 8,
                "gsrsearch": search_term,
                "prop": "imageinfo",
                "iiprop": "url|mime",
                "iiurlwidth": 600,
            },
            headers=WIKI_HEADERS,
            timeout=10,
        )
        if resp.status_code != 200:
            return None
        pages = resp.json().get("query", {}).get("pages", [])
        for page in pages:
            info = (page.get("imageinfo") or [{}])[0]
            mime = (info.get("mime") or "").lower()
            if mime not in {"image/jpeg", "image/png", "image/webp"}:
                continue
            thumb = info.get("thumburl") or info.get("url")
            if not thumb or thumb in _USED_WIKI_URLS:
                continue
            data = _download_valid_jpeg(thumb, WIKI_HEADERS)
            if data:
                _USED_WIKI_URLS.add(thumb)
                return data
    except Exception:
        pass
    return None


def _fetch_openverse_pool(query: str) -> list[bytes]:
    if query in _OPENVERSE_POOL:
        return _OPENVERSE_POOL[query]
    images: list[bytes] = []
    try:
        resp = requests.get(
            "https://api.openverse.org/v1/images/",
            params={"q": query, "page_size": 12, "mature": "false"},
            headers=OPENVERSE_HEADERS,
            timeout=10,
        )
        if resp.status_code == 200:
            for item in resp.json().get("results", []):
                img_url = item.get("thumbnail") or item.get("url")
                if not img_url:
                    continue
                data = _download_valid_jpeg(img_url, OPENVERSE_HEADERS)
                if data:
                    images.append(data)
                    if len(images) >= 8:
                        break
        time.sleep(0.35)
    except Exception:
        pass
    _OPENVERSE_POOL[query] = images
    return images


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


def upload_seed_image(
    bucket: str,
    key: str,
    specific_query: str,
    pool_query: str,
    fallback_title: str,
    fallback_sub: str,
    index: int = 0,
) -> str:
    data = _fetch_wikimedia_image(specific_query)
    if data:
        filename = f"seed/{key}.jpg"
        content_type = "image/jpeg"
    else:
        pool = _fetch_openverse_pool(pool_query)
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
# 10 Vendors & 10 Stores (6 Physical + 4 Online)
# Every vendor gets a unique email, unique password, profile, and vendor_application
# ------------------------------------------------------------------------------
STORES = [
    {
        "name": "Green Upshot",
        "owner_name": "Hamza Tariq",
        "email": "greenupshot@ecowise.pk",
        "password": "GreenUp#2026",
        "contact_number": "03014512001",
        "store_type": "physical",
        "address": "15 MM Alam Road, Block C2, Gulberg III, Lahore, Pakistan",
        "latitude": 31.5112,
        "longitude": 74.3511,
        "phone": "03014512001",
        "website": "https://greenupshot.co",
        "opening_hours": "10:00 AM - 9:00 PM",
        "description": "Sustainable lifestyle brand in Pakistan offering bamboo toothbrushes, wooden hair combs, clay bottles, and glass tumblers.",
        "img_query": "eco friendly store shelf wood",
    },
    {
        "name": "Nashonuma",
        "owner_name": "Zainab Farooq",
        "email": "nashonuma@ecowise.pk",
        "password": "NashEco#2026",
        "contact_number": "03134912044",
        "store_type": "physical",
        "address": "The Enterprise Building, Thokar Niaz Baig, Lahore, Pakistan",
        "latitude": 31.4847,
        "longitude": 74.2421,
        "phone": "+92 313 4912044",
        "website": "https://www.nashonuma.com",
        "opening_hours": "9:30 AM - 7:30 PM",
        "description": "Pioneering Pakistani eco store offering bamboo toothbrushes, silk dental floss, shea butter, and natural home goods.",
        "img_query": "zero waste natural shop",
    },
    {
        "name": "ERB Eco Reusable Bags",
        "owner_name": "Bilal Siddiqui",
        "email": "erbbags@ecowise.pk",
        "password": "ErbBags#2026",
        "contact_number": "03214512003",
        "store_type": "physical",
        "address": "Saddar Packaging & Textile Market, Karachi, Pakistan",
        "latitude": 24.8556,
        "longitude": 67.0226,
        "phone": "03214512003",
        "website": "https://ecobags.pk",
        "opening_hours": "10:00 AM - 8:00 PM",
        "description": "Reusable cotton tote bags, canvas grocery bags, and produce pouches built to replace single-use plastic bags.",
        "img_query": "reusable cotton tote bags store",
    },
    {
        "name": "Target Traders",
        "owner_name": "Usman Butt",
        "email": "targettraders@ecowise.pk",
        "password": "TargetT#2026",
        "contact_number": "03334512004",
        "store_type": "physical",
        "address": "Small Industrial Estate, Sialkot, Punjab, Pakistan",
        "latitude": 32.4945,
        "longitude": 74.5229,
        "phone": "03334512004",
        "website": "https://targetraderpk.com",
        "opening_hours": "9:00 AM - 7:00 PM",
        "description": "Household manufacturer supplying storage baskets, glass pantry jars, bamboo trays, and kitchen organizers.",
        "img_query": "woven basket home organization",
    },
    {
        "name": "SV Bazaar",
        "owner_name": "Sana Raza",
        "email": "svbazaar@ecowise.pk",
        "password": "SvBazar#2026",
        "contact_number": "03454512005",
        "store_type": "physical",
        "address": "Gulshan-e-Iqbal Block 13-D, Karachi, Pakistan",
        "latitude": 24.9180,
        "longitude": 67.0971,
        "phone": "03454512005",
        "website": "https://svbazaar.pk",
        "opening_hours": "10:00 AM - 9:00 PM",
        "description": "Pakistani household retail store featuring biodegradable bagasse plates, bowls, steel spoons, and eco sponges.",
        "img_query": "biodegradable tableware store",
    },
    {
        "name": "Green Home Solutions Pakistan",
        "owner_name": "Ayesha Malik",
        "email": "greenhome@ecowise.pk",
        "password": "GrnHome#2026",
        "contact_number": "03004512006",
        "store_type": "physical",
        "address": "Model Town Link Road, Lahore, Pakistan",
        "latitude": 31.4826,
        "longitude": 74.3239,
        "phone": "03004512006",
        "website": "https://greenhomes.pk",
        "opening_hours": "9:00 AM - 8:00 PM",
        "description": "Sustainable household solutions including glass spray bottles, wool dryer balls, bamboo dishware, and safety razors.",
        "img_query": "sustainable eco friendly kitchen",
    },
    {
        "name": "WBM Home",
        "owner_name": "Omar Qureshi",
        "email": "wbmhome@ecowise.pk",
        "password": "WbmHome#2026",
        "contact_number": "03024512007",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": "03024512007",
        "website": "https://wbm.com.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "WBM Home Pakistan offering plant-based surface cleaners, bio laundry liquids, Himalayan hand wash, and botanical soaps.",
        "img_query": "natural cleaning soap bottles",
    },
    {
        "name": "Central Mart",
        "owner_name": "Hira Nadeem",
        "email": "centralmart@ecowise.pk",
        "password": "CntMart#2026",
        "contact_number": "03124512008",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": "03124512008",
        "website": "https://cybermart.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "Online marketplace in Pakistan for coffee mugs, glass bento boxes, bamboo trays, and kitchen textiles.",
        "img_query": "kitchen tableware ceramic mugs",
    },
    {
        "name": "VSmart.pk",
        "owner_name": "Saad Ahmed",
        "email": "vsmart@ecowise.pk",
        "password": "VSmartP#2026",
        "contact_number": "03314512009",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": "03314512009",
        "website": "https://vmart.pk",
        "opening_hours": "24/7 Online Orders",
        "description": "Online store for insulated steel water bottles, copper flasks, spice racks, and travel cutlery.",
        "img_query": "stainless steel water bottle",
    },
    {
        "name": "EcoPak Pakistan",
        "owner_name": "Danyal Khan",
        "email": "ecopak@ecowise.pk",
        "password": "EcoPakP#2026",
        "contact_number": "03414512010",
        "store_type": "online",
        "address": None,
        "latitude": None,
        "longitude": None,
        "phone": "03414512010",
        "website": "https://ecopakonline.com",
        "opening_hours": "Mon - Sat · 9:00 AM - 7:00 PM",
        "description": "Pakistan eco-packaging store supplying paper coffee cups, paper straws, birchwood cutlery, and kraft bags.",
        "img_query": "kraft paper bags coffee cups",
    },
]

# ------------------------------------------------------------------------------
# 100 Short-Named Products (strictly 2-3 words each; 10 per store = 100 total)
# Tuple format:
#   (store_name, name, brand, category, product_type, price_pkr,
#    material, reusable, recyclable, packaging, certification, description)
# ------------------------------------------------------------------------------
PRODUCTS = [
    # ==================== 1. Green Upshot (10) ====================
    ("Green Upshot", "Bamboo Toothbrush", "Green Upshot", "Personal Care", "Toothbrushes", 350,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable Moso bamboo toothbrush with soft BPA-free bristles."),
    ("Green Upshot", "Bamboo Toothbrush Case", "Green Upshot", "Personal Care", "Toothbrushes", 590,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hollow natural bamboo toothbrush travel box for hygienic carrying."),
    ("Green Upshot", "Plastic Toothbrush", "DailyCare", "Personal Care", "Toothbrushes", 180,
     "Conventional plastic", "Yes", "No", "High", "Explicitly conventional/non-organic",
     "Standard single-polymer plastic toothbrush in sealed blister packaging."),
    ("Green Upshot", "Wooden Hair Comb", "Green Upshot", "Personal Care", "Razors & Grooming", 595,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Anti-static handcrafted natural wooden pocket hair comb."),
    ("Green Upshot", "Wooden Hair Brush", "Green Upshot", "Personal Care", "Razors & Grooming", 1290,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Bamboo cushion hair brush with organic cotton pouch."),
    ("Green Upshot", "Bamboo Straw Set", "Green Upshot", "Kitchen Accessories", "Straws", 650,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Reusable bamboo drinking straws with cleaning brush and cloth bag."),
    ("Green Upshot", "Bamboo Cutlery Set", "Green Upshot", "Kitchen Accessories", "Cutlery & Spoons", 1250,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Roll-up portable bamboo fork, spoon, and knife travel kit."),
    ("Green Upshot", "Glass Tumbler Bottle", "Green Upshot", "Kitchen Accessories", "Cups & Mugs", 2895,
     "Glass", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Reusable glass tumbler with bamboo lid and matching straw."),
    ("Green Upshot", "Clay Water Bottle", "Green Upshot", "Kitchen Accessories", "Bottles & Flasks", 1650,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Natural handcrafted terracotta clay cooling water bottle."),
    ("Green Upshot", "Glazed Clay Tawa", "Green Upshot", "Kitchen Accessories", "Plates & Bowls", 2649,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Food-safe ceramic glazed clay flatbread tawa pan."),

    # ==================== 2. Nashonuma (10) ====================
    ("Nashonuma", "Charcoal Bamboo Toothbrush", "Nashonuma", "Personal Care", "Toothbrushes", 390,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Ergonomic bamboo toothbrush fitted with charcoal-infused bristles."),
    ("Nashonuma", "Kids Bamboo Toothbrush", "Nashonuma", "Personal Care", "Toothbrushes", 290,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Child-sized biodegradable bamboo toothbrush with soft bristles."),
    ("Nashonuma", "Silk Dental Floss", "Nashonuma", "Personal Care", "Oral & Dental Care", 680,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable mint floss housed in a refillable glass bottle."),
    ("Nashonuma", "Plastic Floss Picks", "DailyCare", "Personal Care", "Oral & Dental Care", 340,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Disposable molded virgin plastic dental floss picks."),
    ("Nashonuma", "Neem Wood Comb", "Nashonuma", "Personal Care", "Razors & Grooming", 490,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Wide-tooth antimicrobial organic neem wood hair comb."),
    ("Nashonuma", "Plastic Hair Comb", "StyleBasic", "Personal Care", "Razors & Grooming", 150,
     "Conventional plastic", "Yes", "No", "High", "Explicitly conventional/non-organic",
     "Injection-molded plastic comb wrapped in polythene sleeve."),
    ("Nashonuma", "African Shea Butter", "Marjaan", "Personal Care", "Soaps & Skincare", 1195,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Unrefined natural moisturizing shea butter in reusable metal tin."),
    ("Nashonuma", "Plant Loofah Scrubber", "Nashonuma", "Personal Care", "Soaps & Skincare", 420,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Compostable sun-dried natural gourd bath exfoliating sponge."),
    ("Nashonuma", "Natural Clay Soap", "Nashonuma", "Personal Care", "Soaps & Skincare", 480,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Cold-pressed honey and mineral bar soap in kraft wrap."),
    ("Nashonuma", "Kraft Food Pouches", "Nashonuma", "Storage", "Paper & Packaging", 890,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Recyclable brown kraft pantry storage zip pouches."),

    # ==================== 3. ERB Eco Reusable Bags (10) ====================
    ("ERB Eco Reusable Bags", "Cotton Tote Bag", "ERB Bags", "Shopping", "Reusable Bags", 590,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Washable organic cotton tote built for daily grocery shopping."),
    ("ERB Eco Reusable Bags", "Canvas Grocery Bag", "ERB Bags", "Shopping", "Reusable Bags", 850,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Heavyweight cotton canvas carry bag with reinforced handles."),
    ("ERB Eco Reusable Bags", "Mesh Produce Bags", "ERB Bags", "Shopping", "Reusable Bags", 980,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Set of breathable drawstring cotton fruit and vegetable bags."),
    ("ERB Eco Reusable Bags", "Foldable Recycled Tote", "ERB Bags", "Shopping", "Reusable Bags", 480,
     "Recycled plastic", "Yes", "Yes", "Low", "Not certified",
     "Compact fold-up grocery bag made from recycled plastic bottles."),
    ("ERB Eco Reusable Bags", "Jute Shopping Bag", "ERB Bags", "Shopping", "Reusable Bags", 1120,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Durable burlap jute grocery carryall with stitched handles."),
    ("ERB Eco Reusable Bags", "Plastic Shopping Bags", "MetroWrap", "Shopping", "Reusable Bags", 190,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use thin polythene plastic carrier roll."),
    ("ERB Eco Reusable Bags", "Cotton Bread Bag", "ERB Bags", "Storage", "Food Containers", 640,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Unbleached cotton drawstring bread storage sack."),
    ("ERB Eco Reusable Bags", "Canvas Work Tote", "ERB Bags", "Fashion", "Reusable Bags", 1650,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Minimalist reusable everyday tote stitched from upcycled canvas."),
    ("ERB Eco Reusable Bags", "Canvas Lunch Bag", "ERB Bags", "Shopping", "Food Containers", 1450,
     "Organic natural material", "Yes", "Depends", "Low", "Not certified",
     "Reusable zippered cotton canvas insulated lunch carrier."),
    ("ERB Eco Reusable Bags", "Cotton Laundry Bag", "ERB Bags", "Laundry", "Reusable Bags", 920,
     "Organic natural material", "Yes", "Yes", "Low", "Not certified",
     "Breathable unbleached cotton drawstring laundry hamper bag."),

    # ==================== 4. Target Traders (10) ====================
    ("Target Traders", "Seagrass Storage Basket", "Target Traders", "Storage", "Storage & Organizers", 1950,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hand-braided natural seagrass utility and pantry basket."),
    ("Target Traders", "Bamboo Drawer Tray", "Target Traders", "Storage", "Storage & Organizers", 2150,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Expandable six-slot bamboo kitchen utensil organizer tray."),
    ("Target Traders", "Plastic Drawer Bin", "BasicHome", "Storage", "Storage & Organizers", 420,
     "Conventional plastic", "Yes", "Depends", "Medium", "Not certified",
     "Molded virgin polypropylene utility storage tray."),
    ("Target Traders", "Felt Desk Organizer", "Target Traders", "Home & Living", "Storage & Organizers", 1280,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Collapsible desk organizer crafted from recycled felt fibers."),
    ("Target Traders", "Bamboo Shelf Rack", "Target Traders", "Kitchen Accessories", "Storage & Organizers", 2300,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Stackable bamboo spice and bottle kitchen shelf rack."),
    ("Target Traders", "Glass Pantry Jars", "Target Traders", "Storage", "Food Containers", 1750,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Clear borosilicate storage jars sealed with bamboo lids."),
    ("Target Traders", "Steel Lunch Box", "Target Traders", "Kitchen Accessories", "Food Containers", 2650,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Leak-resistant three-tier stainless steel tiffin box."),
    ("Target Traders", "Plastic Food Tubs", "PackEasy", "Storage", "Food Containers", 360,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Disposable thin plastic takeaway containers with snap lids."),
    ("Target Traders", "Wooden Sink Caddy", "Target Traders", "Home & Living", "Storage & Organizers", 1600,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Reclaimed pine under-sink bottle and brush carryall."),
    ("Target Traders", "Glass Oil Bottle", "Target Traders", "Kitchen Accessories", "Bottles & Flasks", 980,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Refillable glass olive oil dispenser with steel pour spout."),

    # ==================== 5. SV Bazaar (10) ====================
    ("SV Bazaar", "Bagasse Dinner Plates", "SV Eco", "Dining", "Plates & Bowls", 890,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Heavy-duty compostable plates pressed from natural sugarcane fiber."),
    ("SV Bazaar", "Bagasse Soup Bowls", "SV Eco", "Dining", "Plates & Bowls", 790,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Unbleached biodegradable plant-fiber bowls for hot meals."),
    ("SV Bazaar", "Foam Dinner Plates", "PartyPak", "Dining", "Plates & Bowls", 260,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Disposable expanded polystyrene foam dinner plates."),
    ("SV Bazaar", "Bamboo Salad Bowl", "SV Eco", "Dining", "Plates & Bowls", 1650,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hand-finished solid bamboo wood family salad serving bowl."),
    ("SV Bazaar", "Palm Leaf Trays", "SV Eco", "Dining", "Plates & Bowls", 1180,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Heat-pressed fallen palm leaf compostable serving platters."),
    ("SV Bazaar", "Steel Serving Spoons", "SV Eco", "Dining", "Cutlery & Spoons", 1420,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Durable stainless steel dining table serving spoon pair."),
    ("SV Bazaar", "Plastic Party Spoons", "QuickServe", "Dining", "Cutlery & Spoons", 220,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use polystyrene plastic spoons in polythene pack."),
    ("SV Bazaar", "Cotton Kitchen Apron", "SV Eco", "Fashion", "Apparel & Textiles", 1350,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Natural cotton kitchen cooking apron with front pockets."),
    ("SV Bazaar", "Cellulose Scrub Sponges", "SV Eco", "Cleaning", "Dishwashing", 460,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable plant-cellulose and coconut-husk dish pads."),
    ("SV Bazaar", "Nylon Scrub Sponges", "SparkleQuick", "Cleaning", "Dishwashing", 240,
     "Conventional plastic", "Yes", "No", "High", "Explicitly conventional/non-organic",
     "Synthetic petroleum-foam dishwashing sponges."),

    # ==================== 6. Green Home Solutions Pakistan (10) ====================
    ("Green Home Solutions Pakistan", "Wool Dryer Balls", "Green Home", "Laundry", "Laundry Care", 1450,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Reusable pure wool balls that naturally soften laundry."),
    ("Green Home Solutions Pakistan", "Scented Dryer Sheets", "FreshSpin", "Laundry", "Laundry Care", 680,
     "Mixed materials", "No", "No", "High", "Explicitly conventional/non-organic",
     "Disposable synthetic fragrance fabric softener sheets."),
    ("Green Home Solutions Pakistan", "Glass Spray Bottle", "Green Home", "Cleaning", "Cleaners & Sprays", 750,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Refillable UV-safe amber glass trigger spray bottle."),
    ("Green Home Solutions Pakistan", "Bamboo Dish Brush", "Green Home", "Cleaning", "Dishwashing", 620,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Wooden dish scrubbing brush with natural plant bristles."),
    ("Green Home Solutions Pakistan", "Castile Dish Soap", "Green Home", "Cleaning", "Dishwashing", 540,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Zero-plastic olive oil solid dishwashing soap block."),
    ("Green Home Solutions Pakistan", "Linen Kitchen Towels", "Green Home", "Home & Living", "Apparel & Textiles", 1180,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Washable organic cotton-linen towels replacing paper towels."),
    ("Green Home Solutions Pakistan", "Steel Safety Razor", "Green Home", "Personal Care", "Razors & Grooming", 2250,
     "Stainless steel", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Zero-plastic solid steel double-edge shaving razor."),
    ("Green Home Solutions Pakistan", "Plastic Disposable Razors", "QuickShave", "Personal Care", "Razors & Grooming", 390,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use plastic twin-blade disposable razors in blister pack."),
    ("Green Home Solutions Pakistan", "Acacia Glass Jar", "Green Home", "Storage", "Food Containers", 1190,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Airtight glass canister topped with sustainable acacia wood lid."),
    ("Green Home Solutions Pakistan", "Organic Cotton Throw", "Green Home", "Home & Living", "Apparel & Textiles", 3250,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Handwoven GOTS-certified unbleached cotton sofa throw."),

    # ==================== 7. WBM Home (10) ====================
    ("WBM Home", "Plant Surface Cleaner", "WBM Home", "Cleaning", "Cleaners & Sprays", 890,
     "Recycled plastic", "Yes", "Yes", "Medium", "Certified organic/sustainable",
     "Biodegradable citrus multi-surface cleaner in recycled bottle."),
    ("WBM Home", "Eco Glass Spray", "WBM Home", "Cleaning", "Cleaners & Sprays", 760,
     "Recycled plastic", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Ammonia-free plant-based glass and mirror spray cleaner."),
    ("WBM Home", "Bleach Surface Spray", "BrightChem", "Cleaning", "Cleaners & Sprays", 450,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Harsh chlorine chemical surface spray in virgin plastic bottle."),
    ("WBM Home", "Bio Laundry Liquid", "WBM Home", "Laundry", "Laundry Care", 1590,
     "Recycled plastic", "No", "Yes", "Medium", "Certified organic/sustainable",
     "Phosphate-free plant enzymatic liquid laundry detergent."),
    ("WBM Home", "Chemical Laundry Detergent", "UltraSuds", "Laundry", "Laundry Care", 950,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Synthetic optical-brightener detergent in thick virgin plastic jug."),
    ("WBM Home", "Himalayan Hand Wash", "WBM Home", "Personal Care", "Soaps & Skincare", 840,
     "Recycled plastic", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Sulfate-free Himalayan pink salt natural liquid hand soap."),
    ("WBM Home", "Lavender Soap Bar", "WBM Home", "Personal Care", "Soaps & Skincare", 690,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Botanical cold-process lavender soap bar in paper box."),
    ("WBM Home", "Plant Dish Liquid", "WBM Home", "Cleaning", "Dishwashing", 720,
     "Recycled plastic", "No", "Yes", "Medium", "Certified organic/sustainable",
     "Plant-derived biodegradable dishwashing liquid gentle on hands."),
    ("WBM Home", "Bamboo Cleaning Cloths", "WBM Home", "Cleaning", "Apparel & Textiles", 640,
     "Recycled material", "Yes", "Yes", "Low", "Not certified",
     "Washable reusable kitchen cloths woven with recycled bamboo fiber."),
    ("WBM Home", "Bamboo Window Squeegee", "WBM Home", "Cleaning", "Cleaners & Sprays", 1120,
     "Bamboo / wood", "Yes", "Yes", "Low", "Not certified",
     "Natural rubber blade squeegee with ergonomic bamboo handle."),

    # ==================== 8. Central Mart (10) ====================
    ("Central Mart", "Ceramic Coffee Mug", "Central Mart", "Dining", "Cups & Mugs", 920,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Kiln-fired reusable ceramic coffee mug with lead-free glaze."),
    ("Central Mart", "Bamboo Coffee Mug", "Central Mart", "Kitchen Accessories", "Cups & Mugs", 1150,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Lightweight reusable bamboo-fiber travel coffee cup with lid."),
    ("Central Mart", "Plastic Coffee Cups", "CupQuick", "Dining", "Cups & Mugs", 290,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use white polystyrene disposable hot drink cups."),
    ("Central Mart", "Glass Bento Boxes", "Central Mart", "Kitchen Accessories", "Food Containers", 2550,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Borosilicate glass meal prep containers with bamboo lids."),
    ("Central Mart", "Bamboo Cutlery Tray", "Central Mart", "Kitchen Accessories", "Storage & Organizers", 2350,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Expandable bamboo kitchen drawer tray for cutlery and utensils."),
    ("Central Mart", "Wooden Salad Servers", "Central Mart", "Kitchen Accessories", "Cutlery & Spoons", 790,
     "Bamboo / wood", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Hand-carved acacia hardwood salad spoon and fork pair."),
    ("Central Mart", "Steel Shelf Basket", "Central Mart", "Storage", "Storage & Organizers", 1450,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Rustproof stainless steel under-shelf kitchen wire organizer."),
    ("Central Mart", "Cotton Tea Towels", "Central Mart", "Kitchen Accessories", "Apparel & Textiles", 880,
     "Organic natural material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Absorbent unbleached organic cotton kitchen dish towels."),
    ("Central Mart", "Steel Soap Pump", "Central Mart", "Personal Care", "Soaps & Skincare", 1290,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Refillable brushed stainless steel liquid soap dispenser bottle."),
    ("Central Mart", "Silicone Straws Set", "Central Mart", "Kitchen Accessories", "Straws", 650,
     "Mixed materials", "Yes", "Depends", "Low", "Not certified",
     "Flexible reusable drinking straws inside pocket travel case."),

    # ==================== 9. VSmart.pk (10) ====================
    ("VSmart.pk", "Steel Water Bottle", "VSmart", "Kitchen Accessories", "Bottles & Flasks", 2400,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Food-grade reusable stainless steel everyday water bottle."),
    ("VSmart.pk", "Vacuum Steel Flask", "VSmart", "Kitchen Accessories", "Bottles & Flasks", 3450,
     "Stainless steel", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Double-wall insulated stainless steel thermal vacuum water flask."),
    ("VSmart.pk", "Copper Water Bottle", "VSmart", "Kitchen Accessories", "Bottles & Flasks", 2950,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Hammered reusable pure metal hydration vessel without plastic liner."),
    ("VSmart.pk", "Plastic Water Bottle", "ClearDrop", "Kitchen Accessories", "Bottles & Flasks", 250,
     "Conventional plastic", "No", "Depends", "High", "Explicitly conventional/non-organic",
     "Pack of disposable virgin PET plastic drinking water bottles."),
    ("VSmart.pk", "Steel Coffee Tumbler", "VSmart", "Dining", "Cups & Mugs", 2150,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Insulated stainless steel commuter mug replacing disposable cups."),
    ("VSmart.pk", "Glass Water Pitcher", "VSmart", "Dining", "Bottles & Flasks", 1950,
     "Glass", "Yes", "Yes", "Low", "Not certified",
     "Heat-resistant glass dining water carafe with stainless lid."),
    ("VSmart.pk", "Steel Spice Rack", "VSmart", "Kitchen Accessories", "Storage & Organizers", 3200,
     "Mixed materials", "Yes", "Yes", "Low", "Not certified",
     "Refillable glass spice jars on a steel rotating rack."),
    ("VSmart.pk", "Metal Travel Cutlery", "VSmart", "Kitchen Accessories", "Cutlery & Spoons", 1650,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Reusable lightweight stainless steel spork and chopsticks kit."),
    ("VSmart.pk", "Metal Telescopic Straw", "VSmart", "Kitchen Accessories", "Straws", 580,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Pocket stainless steel collapsible straw with cleaning brush."),
    ("VSmart.pk", "Steel Food Thermos", "VSmart", "Kitchen Accessories", "Food Containers", 2850,
     "Stainless steel", "Yes", "Yes", "Low", "Not certified",
     "Wide-mouth insulated stainless lunch jar keeping food warm."),

    # ==================== 10. EcoPak Pakistan (10) ====================
    ("EcoPak Pakistan", "Paper Coffee Cups", "EcoPak", "Dining", "Cups & Mugs", 980,
     "Recycled material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Compostable double-wall unbleached kraft paper coffee cups."),
    ("EcoPak Pakistan", "Paper Straws", "EcoPak", "Dining", "Straws", 420,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable three-ply sturdy kraft paper drinking straws."),
    ("EcoPak Pakistan", "Plastic Straws", "SipFast", "Dining", "Straws", 160,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Single-use conventional polypropylene plastic drinking straws."),
    ("EcoPak Pakistan", "Birchwood Cutlery", "EcoPak", "Dining", "Cutlery & Spoons", 480,
     "Bamboo / wood", "No", "Yes", "Low", "Certified organic/sustainable",
     "Smooth chemical-free compostable birchwood spoons, forks, and knives."),
    ("EcoPak Pakistan", "Bagasse Meal Boxes", "EcoPak", "Dining", "Food Containers", 1250,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Molded sugarcane fiber compostable takeaway food clamshell boxes."),
    ("EcoPak Pakistan", "Plastic Meal Boxes", "QuickBox", "Dining", "Food Containers", 520,
     "Conventional plastic", "No", "No", "High", "Explicitly conventional/non-organic",
     "Conventional disposable petroleum-plastic takeaway meal boxes."),
    ("EcoPak Pakistan", "Paper Bags", "EcoPak", "Shopping", "Reusable Bags", 850,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Thick 100% recycled unbleached kraft twist-handle paper bags."),
    ("EcoPak Pakistan", "Bagasse Meal Plates", "EcoPak", "Dining", "Plates & Bowls", 920,
     "Organic natural material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Biodegradable compartment sugarcane plates replacing foam trays."),
    ("EcoPak Pakistan", "Kraft Shipping Boxes", "EcoPak", "Storage", "Paper & Packaging", 1750,
     "Recycled material", "Yes", "Yes", "Low", "Certified organic/sustainable",
     "Corrugated 100% recycled cardboard e-commerce mailing boxes."),
    ("EcoPak Pakistan", "Kraft Bakery Boxes", "EcoPak", "Kitchen Accessories", "Paper & Packaging", 1100,
     "Recycled material", "No", "Yes", "Low", "Certified organic/sustainable",
     "Plastic-window-free recycled kraft paper pastry boxes."),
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


def _get_or_create_vendor_user(s: dict) -> str:
    """Finds an existing auth user by email or creates an approved vendor account."""
    email = s["email"].lower()
    user_id = None

    # 1. Check auth.users first via admin.list_users
    try:
        resp = supabase.auth.admin.list_users()
        users = resp.users if hasattr(resp, "users") else resp
        for u in (users or []):
            if (getattr(u, "email", "") or "").lower() == email:
                user_id = u.id
                break
    except Exception:
        pass

    # 2. Create auth user if not present
    if user_id is None:
        created = supabase.auth.admin.create_user({
            "email": email,
            "password": s["password"],
            "email_confirm": True,
            "user_metadata": {
                "name": s["owner_name"],
                "role": "vendor",
                "contact_number": s["contact_number"],
            },
        })
        user_id = created.user.id
    else:
        # Ensure password & metadata match credentials table if re-run
        try:
            supabase.auth.admin.update_user_by_id(
                user_id,
                {
                    "password": s["password"],
                    "email_confirm": True,
                    "user_metadata": {
                        "name": s["owner_name"],
                        "role": "vendor",
                        "contact_number": s["contact_number"],
                    },
                },
            )
        except Exception:
            pass

    # 3. Upsert profile as approved vendor
    supabase.table("profiles").upsert({
        "id": user_id,
        "name": s["owner_name"],
        "email": email,
        "role": "vendor",
        "vendor_status": "approved",
        "contact_number": s["contact_number"],
        "rejection_reason": None,
        "profile_completed": True,
        "onboarding_completed": True,
    }).execute()

    return user_id


def seed_all():
    assert len(STORES) == 10
    assert len(PRODUCTS) == 100
    for item in PRODUCTS:
        words = item[1].split()
        assert 1 <= len(words) <= 3, f"Name exceeds 3 words: {item[1]}"

    print(f"Verified {len(STORES)} stores and {len(PRODUCTS)} short-named products (max 3 words).\n")

    # ------------------------------------------------------------------
    # 1. Cleanly replace any old seeded rows for these 10 store names
    #    (Never touches user-created stores like 'Eco pak')
    # ------------------------------------------------------------------
    seed_store_names = [s["name"] for s in STORES]
    existing_rows = supabase.table("stores").select("id, name").in_("name", seed_store_names).execute().data or []
    existing_store_by_name: dict[str, str] = {}

    for old in existing_rows:
        old_id = old["id"]
        old_name = old["name"]
        if old_name not in existing_store_by_name:
            existing_store_by_name[old_name] = old_id
        # Remove old seed products for this store so long-named items don't linger
        old_prods = supabase.table("products").select("id").eq("store_id", old_id).execute().data or []
        for p in old_prods:
            try:
                supabase.table("products").delete().eq("id", p["id"]).execute()
            except Exception:
                pass

    # ------------------------------------------------------------------
    # 2. Create/link 10 Vendor accounts + 10 Stores + 10 Vendor Applications
    # ------------------------------------------------------------------
    store_ids: dict[str, str] = {}

    for idx, s in enumerate(STORES):
        vendor_id = _get_or_create_vendor_user(s)
        img_url = upload_seed_image(
            bucket="store-images",
            key=slugify(s["name"]),
            specific_query=s["img_query"],
            pool_query=s["img_query"],
            fallback_title=s["name"],
            fallback_sub=s["store_type"].upper(),
            index=idx,
        )

        store_payload = {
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
            "vendor_id": vendor_id,
            "is_approved": True,
        }

        if s["name"] in existing_store_by_name:
            store_id = existing_store_by_name[s["name"]]
            supabase.table("stores").update(store_payload).eq("id", store_id).execute()
        else:
            row = supabase.table("stores").insert(store_payload).execute().data[0]
            store_id = row["id"]

        store_ids[s["name"]] = store_id

        # Upsert/replace approved vendor_applications row so Admin -> Vendors shows all 10
        supabase.table("vendor_applications").delete().eq("user_id", vendor_id).execute()
        supabase.table("vendor_applications").insert({
            "user_id": vendor_id,
            "owner_name": s["owner_name"],
            "email": s["email"].lower(),
            "contact_number": s["contact_number"],
            "store_name": s["name"],
            "store_address": s["address"] or (s["website"] or "Online Store"),
            "store_description": s["description"],
            "store_type": s["store_type"],
            "store_image_url": img_url,
            "status": "approved",
            "store_id": store_id,
        }).execute()

        print(f"Vendor + Store ready ({s['store_type']}): {s['name']} -> {s['email']}")

    # ------------------------------------------------------------------
    # 3. Insert all 100 short-named products with dynamic Eco-Score + photos
    # ------------------------------------------------------------------
    existing_products = {
        (r["store_id"], r["name"])
        for r in (supabase.table("products").select("store_id, name").execute().data or [])
    }

    inserted_count = 0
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
            continue

        eco_score = calculate_eco_score(material, reusable, recyclable, packaging, certification)
        pool_query = _QUERY_BY_PRODUCT_TYPE.get(product_type, "eco friendly product")
        img_url = upload_seed_image(
            bucket="product-images",
            key=f"{slugify(store_name)}_{slugify(name)}",
            specific_query=name,
            pool_query=pool_query,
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
        supabase.table("products").insert(payload).execute()
        inserted_count += 1
        print(f"  [{inserted_count}/100] {name} | {category} | {product_type} | Eco {eco_score}")

    # ------------------------------------------------------------------
    # 4. Generate & save MiniLM embeddings for any product missing an embedding
    # ------------------------------------------------------------------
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

    print("\n" + "=" * 72)
    print("SEEDED VENDOR LOGIN CREDENTIALS (10 Stores = 6 Physical + 4 Online)")
    print("=" * 72)
    for s in STORES:
        print(f"{s['name']:<30} | {s['store_type']:<8} | {s['email']:<26} | {s['password']}")
    print("=" * 72)
    print("Seed complete!")


if __name__ == "__main__":
    seed_all()
