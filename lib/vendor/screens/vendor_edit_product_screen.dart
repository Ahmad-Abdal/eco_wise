import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../admin/providers/add_product_providers.dart';
import '../../core/constants/categories.dart';
import '../../core/constants/product_types.dart';
import '../../core/services/ai_api_service.dart';
import '../../core/utils/eco_score.dart';
import '../../core/utils/form_validators.dart';
import '../providers/vendor_dashboard_providers.dart';

class VendorEditProductScreen extends ConsumerStatefulWidget {
  final String productId;

  const VendorEditProductScreen({Key? key, required this.productId}) : super(key: key);

  @override
  ConsumerState<VendorEditProductScreen> createState() => VendorEditProductScreenState();
}

class VendorEditProductScreenState extends ConsumerState<VendorEditProductScreen> {
  static const Color pureWhite = Colors.white;
  static const Color textDark = Color(0xFF1A1A1A);
  static const Color textGray = Color(0xFF6B6B6B);
  static const Color primaryGreen = Color(0xFF1B7A43);
  static const Color lightGreenBg = Color(0xFFE7F4EC);
  static const Color borderGray = Color(0xFFE0E0E0);
  static const Color sectionFill = Color(0xFFF7F8F6);

  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final brandController = TextEditingController();
  final descriptionController = TextEditingController();
  final priceController = TextEditingController();

  bool isLoading = true;
  bool isSaving = false;
  String? storeId;
  String? existingImageUrl;
  File? newImageFile;
  String? selectedCategory;
  String? selectedProductType;

  String material = 'Recycled material';
  String reusable = 'Yes';
  String recyclable = 'Yes';
  String certification = 'Certified organic/sustainable';
  String packaging = 'Low';

  int get liveEcoScore => EcoScoreCalculator.calculate(
        material: material,
        reusable: reusable,
        recyclable: recyclable,
        packaging: packaging,
        certification: certification,
      );

  @override
  void initState() {
    super.initState();
    loadProduct();
  }

  @override
  void dispose() {
    nameController.dispose();
    brandController.dispose();
    descriptionController.dispose();
    priceController.dispose();
    super.dispose();
  }

  Future<void> loadProduct() async {
    try {
      final row = await Supabase.instance.client
          .from('products')
          .select()
          .eq('id', widget.productId)
          .maybeSingle();

      if (!mounted || row == null) return;
      setState(() {
        nameController.text = row['name'] as String? ?? '';
        brandController.text = row['brand'] as String? ?? '';
        descriptionController.text = row['description'] as String? ?? '';
        priceController.text = ((row['price'] as num?) ?? 0).toString();
        selectedCategory = row['category'] as String?;
        final rawType = row['product_type'] as String?;
        selectedProductType = (rawType != null && productTypes.contains(rawType)) ? rawType : null;
        material = row['material'] as String? ?? material;
        recyclable = row['recyclable'] as String? ?? recyclable;
        reusable = row['reusable'] as String? ?? reusable;
        certification = row['certification'] as String? ?? certification;
        packaging = row['packaging'] as String? ?? packaging;
        existingImageUrl = row['image_url'] as String?;
        storeId = row['store_id'] as String?;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load product: $e')),
      );
    }
  }

  Future<void> pickNewImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      setState(() => newImageFile = File(picked.path));
    }
  }

  Future<void> handleUpdate() async {
    if (!formKey.currentState!.validate()) return;
    if (selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a category')),
      );
      return;
    }
    if (selectedProductType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a product type')),
      );
      return;
    }

    setState(() => isSaving = true);
    final supabase = Supabase.instance.client;

    try {
      String? imageUrl = existingImageUrl;
      if (newImageFile != null) {
        final ext = newImageFile!.path.split('.').last;
        final fileName = 'product_${widget.productId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
        final storagePath = 'products/$fileName';
        await supabase.storage.from('product-images').upload(storagePath, newImageFile!);
        imageUrl = supabase.storage.from('product-images').getPublicUrl(storagePath);
      }

      final ecoScore = liveEcoScore;
      await supabase.from('products').update({
        'name': nameController.text.trim(),
        'brand': brandController.text.trim().isEmpty ? null : brandController.text.trim(),
        'category': selectedCategory,
        'product_type': selectedProductType,
        'description': descriptionController.text.trim().isEmpty ? null : descriptionController.text.trim(),
        'price': double.tryParse(priceController.text.trim()) ?? 0,
        'image_url': imageUrl,
        'material': material,
        'recyclable': recyclable,
        'reusable': reusable,
        'certification': certification,
        'packaging': packaging,
        'eco_score': ecoScore,
      }).eq('id', widget.productId);

      // Re-embed product in background with updated attributes
      unawaited(AiApiService.embedProduct(widget.productId));

      if (storeId != null) {
        ref.invalidate(vendorStoreProductsProvider(storeId!));
        ref.invalidate(vendorMetricsProvider(storeId!));
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Product updated successfully')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update product: $e'), backgroundColor: Colors.redAccent),
      );
    }
  }

  InputDecoration buildInputDecoration({required String label, required IconData icon}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: textGray, fontSize: 14),
      prefixIcon: Icon(icon, color: primaryGreen),
      filled: true,
      fillColor: sectionFill,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: borderGray)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: borderGray)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: primaryGreen, width: 1.5)),
    );
  }

  Widget buildDropdown({
    required String label,
    required IconData icon,
    required String value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: buildInputDecoration(label: label, icon: icon),
      dropdownColor: pureWhite,
      style: const TextStyle(color: textDark),
      items: options.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Scaffold(
        backgroundColor: pureWhite,
        appBar: AppBar(backgroundColor: pureWhite, elevation: 0),
        body: const Center(child: CircularProgressIndicator(color: primaryGreen)),
      );
    }

    final existingBrandsAsync = ref.watch(existingBrandsProvider);

    return Scaffold(
      backgroundColor: pureWhite,
      appBar: AppBar(
        backgroundColor: pureWhite,
        elevation: 0,
        iconTheme: const IconThemeData(color: textDark),
        title: const Text('Edit Product', style: TextStyle(color: textDark, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: GestureDetector(
                    onTap: pickNewImage,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: sectionFill,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderGray),
                        image: newImageFile != null
                            ? DecorationImage(image: FileImage(newImageFile!), fit: BoxFit.cover)
                            : (existingImageUrl != null && existingImageUrl!.isNotEmpty)
                                ? DecorationImage(image: NetworkImage(existingImageUrl!), fit: BoxFit.cover)
                                : null,
                      ),
                      child: newImageFile == null && (existingImageUrl == null || existingImageUrl!.isEmpty)
                          ? const Icon(Icons.add_a_photo_outlined, color: primaryGreen, size: 32)
                          : null,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                const Center(
                  child: Text('Tap to change product photo', style: TextStyle(color: textGray, fontSize: 12)),
                ),
                const SizedBox(height: 24),

                TextFormField(
                  controller: nameController,
                  style: const TextStyle(color: textDark),
                  decoration: buildInputDecoration(label: 'Product Name', icon: Icons.inventory_2_outlined),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return 'Enter product name';
                    if (t.length < 2) return 'Product name must be at least 2 characters';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  decoration: buildInputDecoration(label: 'Category', icon: Icons.category_outlined),
                  dropdownColor: pureWhite,
                  style: const TextStyle(color: textDark),
                  hint: const Text('Select a category'),
                  items: productCategories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                  onChanged: (v) => setState(() => selectedCategory = v),
                  validator: (v) => v == null ? 'Select a category' : null,
                ),
                const SizedBox(height: 16),

                DropdownButtonFormField<String>(
                  value: selectedProductType,
                  decoration: buildInputDecoration(label: 'Product Type', icon: Icons.style_outlined),
                  dropdownColor: pureWhite,
                  style: const TextStyle(color: textDark),
                  hint: const Text('Select a product type'),
                  items: productTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setState(() => selectedProductType = v),
                  validator: (v) => v == null ? 'Select a product type' : null,
                ),
                const SizedBox(height: 16),

                existingBrandsAsync.when(
                  loading: () => TextFormField(
                    controller: brandController,
                    style: const TextStyle(color: textDark),
                    decoration: buildInputDecoration(label: 'Brand (optional)', icon: Icons.label_outline),
                  ),
                  error: (_, __) => TextFormField(
                    controller: brandController,
                    style: const TextStyle(color: textDark),
                    decoration: buildInputDecoration(label: 'Brand (optional)', icon: Icons.label_outline),
                  ),
                  data: (brands) => Autocomplete<String>(
                    initialValue: TextEditingValue(text: brandController.text),
                    optionsBuilder: (textVal) {
                      if (textVal.text.isEmpty) return brands;
                      return brands.where((b) => b.toLowerCase().contains(textVal.text.toLowerCase()));
                    },
                    onSelected: (sel) => brandController.text = sel,
                    fieldViewBuilder: (ctx, ctrl, fNode, _) {
                      ctrl.addListener(() => brandController.text = ctrl.text);
                      return TextFormField(
                        controller: ctrl,
                        focusNode: fNode,
                        style: const TextStyle(color: textDark),
                        decoration: buildInputDecoration(label: 'Brand (optional)', icon: Icons.label_outline),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: descriptionController,
                  maxLines: 3,
                  style: const TextStyle(color: textDark),
                  decoration: buildInputDecoration(label: 'Description (optional)', icon: Icons.notes_outlined),
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(color: textDark),
                  decoration: buildInputDecoration(label: 'Price', icon: Icons.attach_money_rounded),
                  validator: (v) => FormValidators.validatePrice(v),
                ),
                const SizedBox(height: 16),

                buildDropdown(
                  label: 'Material',
                  icon: Icons.eco_outlined,
                  value: material,
                  options: EcoScoreCalculator.materialScores.keys.toList(),
                  onChanged: (v) => setState(() => material = v!),
                ),
                const SizedBox(height: 16),

                buildDropdown(
                  label: 'Recyclable',
                  icon: Icons.recycling_outlined,
                  value: recyclable,
                  options: const ['Yes', 'Depends', 'No', 'Unknown'],
                  onChanged: (v) => setState(() => recyclable = v!),
                ),
                const SizedBox(height: 16),

                buildDropdown(
                  label: 'Reusable',
                  icon: Icons.autorenew_rounded,
                  value: reusable,
                  options: const ['Yes', 'No', 'Unknown'],
                  onChanged: (v) => setState(() => reusable = v!),
                ),
                const SizedBox(height: 16),

                buildDropdown(
                  label: 'Sustainable Certification',
                  icon: Icons.verified_outlined,
                  value: certification,
                  options: const [
                    'Certified organic/sustainable',
                    'Not certified',
                    'Explicitly conventional/non-organic',
                    'Unknown',
                  ],
                  onChanged: (v) => setState(() => certification = v!),
                ),
                const SizedBox(height: 16),

                buildDropdown(
                  label: 'Packaging',
                  icon: Icons.inventory_outlined,
                  value: packaging,
                  options: const ['Low', 'Medium', 'High', 'Unknown'],
                  onChanged: (v) => setState(() => packaging = v!),
                ),
                const SizedBox(height: 20),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: lightGreenBg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Eco Score (auto-calculated)',
                        style: TextStyle(color: textDark, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '$liveEcoScore',
                        style: const TextStyle(
                          color: primaryGreen,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),

                SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryGreen,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: isSaving ? null : handleUpdate,
                    child: isSaving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.4, valueColor: AlwaysStoppedAnimation(Colors.white)),
                          )
                        : const Text('Update Product', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
