// Functional substitute groups used to filter AI greener-swap alternatives
// before MiniLM ranking, preventing unrelated items (e.g. spoons vs mugs)
// from appearing as substitutes for a scanned product.
const productTypes = [
  'Bottles & Flasks',
  'Cups & Mugs',
  'Straws',
  'Cutlery & Spoons',
  'Plates & Bowls',
  'Food Containers',
  'Storage & Organizers',
  'Reusable Bags',
  'Toothbrushes',
  'Oral & Dental Care',
  'Soaps & Skincare',
  'Razors & Grooming',
  'Cleaners & Sprays',
  'Dishwashing',
  'Laundry Care',
  'Apparel & Textiles',
  'Paper & Packaging',
  'Other',
];
