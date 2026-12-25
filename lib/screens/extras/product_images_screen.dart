import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repositories/product_repository.dart';
import '../../l10n/app_strings.dart';
import '../../l10n/extras_v5_strings.dart';
import '../../models/models.dart';
import '../../services/platform/desktop_platform.dart';
import '../../services/product_image_storage.dart';
import '../../state/branch_state.dart';
import '../../theme/app_spacing.dart';
import '../../utils/type_parsers.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_page.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_search_field.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/loading_state.dart';

/// إدارة صور المنتجات (رابط صورة أو Data URI أو صورة محلية من الكاميرا/المعرض)
/// التي تظهر في منيو الشبكة المحلية.
class ProductImagesScreen extends StatefulWidget {
  const ProductImagesScreen({super.key});

  @override
  State<ProductImagesScreen> createState() => _ProductImagesScreenState();
}

class _ProductImagesScreenState extends State<ProductImagesScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Product> _products = <Product>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final branchId = context.read<BranchState>().currentBranchId;
      final products = await context.read<ProductRepository>().list(branchId: branchId);
      if (!mounted) return;
      setState(() {
        _products = products;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveImage(Product product, String url) async {
    final strings = context.s;
    if (product.id == null) return;
    final value = url.trim();
    await context.read<AppDatabase>().db.update(
      'products',
      <String, Object?>{
        'image_url': value.isEmpty ? null : value,
        'updated_at': isoNow(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[product.id],
    );
    if (!mounted) return;
    showAppSnackBar(context, v5Text(strings, 'x5_image_saved'), type: AppSnackType.success);
    await _load();
  }

  Future<void> _pickAndSave(Product product, ImageSource source) async {
    try {
      final path = await ProductImageStorage.pick(source);
      if (path == null || !mounted) return;
      await _saveImage(product, path);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, v5Text(context.s, 'x5_image_pick_failed'), type: AppSnackType.error);
    }
  }

  Widget? _preview(String? url, double size) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('data:image')) {
      final index = url.indexOf(',');
      if (index < 0) return null;
      try {
        final bytes = base64Decode(url.substring(index + 1));
        return Image.memory(bytes, width: size, height: size, fit: BoxFit.cover);
      } catch (_) {
        return null;
      }
    }
    if (url.startsWith('http')) {
      return Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, size: size * 0.5),
      );
    }
    final file = File(url);
    if (file.existsSync()) {
      return Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, size: size * 0.5),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final width = MediaQuery.of(context).size.width;
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _products
        : _products
            .where((p) =>
                p.name.toLowerCase().contains(query) || (p.barcode ?? '').toLowerCase().contains(query))
            .toList();
    final previewSize = width >= 700 ? 96.0 : 72.0;
    return AppPage(
      title: v5Text(strings, 'x5_images_title'),
      body: _loading
          ? const LoadingState()
          : ListView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              children: <Widget>[
                AppSearchField(
                  controller: _searchController,
                  hint: strings.t('search_products'),
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(_searchController.clear),
                ),
                const SizedBox(height: AppSpacing.md),
                if (filtered.isEmpty)
                  EmptyState(
                    icon: Icons.image_outlined,
                    title: strings.t('no_products'),
                    message: strings.t('no_products_desc'),
                  )
                else
                  for (final product in filtered)
                    _ProductImageCard(
                      key: ValueKey<int?>(product.id),
                      product: product,
                      previewSize: previewSize,
                      preview: _preview(product.imageUrl, previewSize),
                      onSave: (value) => _saveImage(product, value),
                      onPick: (source) => _pickAndSave(product, source),
                    ),
              ],
            ),
    );
  }
}

class _ProductImageCard extends StatefulWidget {
  const _ProductImageCard({
    super.key,
    required this.product,
    required this.previewSize,
    required this.preview,
    required this.onSave,
    required this.onPick,
  });

  final Product product;
  final double previewSize;
  final Widget? preview;
  final ValueChanged<String> onSave;
  final ValueChanged<ImageSource> onPick;

  @override
  State<_ProductImageCard> createState() => _ProductImageCardState();
}

class _ProductImageCardState extends State<_ProductImageCard> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.product.imageUrl ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _showPickOptions() async {
    final strings = context.s;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (supportsCameraScanner)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(v5Text(strings, 'x5_pick_camera')),
                onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(v5Text(strings, 'x5_pick_gallery')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) widget.onPick(source);
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            child: Container(
              width: widget.previewSize,
              height: widget.previewSize,
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: widget.preview ?? Icon(Icons.image_outlined, color: Theme.of(context).disabledColor),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(widget.product.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    labelText: v5Text(strings, 'x5_image_url'),
                    hintText: v5Text(strings, 'x5_image_hint'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: _showPickOptions,
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                    label: Text(v5Text(strings, 'x5_pick_image')),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: ElevatedButton.icon(
                    onPressed: () => widget.onSave(_controller.text),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(v5Text(strings, 'x5_save_image')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
