import 'package:flutter/material.dart';

import '../../models/category_model.dart';

import '../../design_system/app_colors.dart';
import '../../models/admin_models.dart';
import '../../services/admin_api.dart';
import '../../services/api_client.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/settings_parts.dart';
import '../../design_system/bota_icons.dart';

class AdminCategoriesScreen extends StatefulWidget {
  const AdminCategoriesScreen({super.key});
  @override
  State<AdminCategoriesScreen> createState() => _AdminCategoriesScreenState();
}

class _AdminCategoriesScreenState extends State<AdminCategoriesScreen> {
  late Future<List<AdminCategory>> _categories;

  @override
  void initState() {
    super.initState();
    _categories = AdminApi.instance.categories();
  }

  void _reload() => setState(() {
    _categories = AdminApi.instance.categories();
  });

  Future<void> _edit([AdminCategory? category]) async {
    final name = TextEditingController(text: category?.name ?? '');
    String icon = CategoryModel.iconKeys.contains(category?.iconName)
        ? category!.iconName
        : 'other';
    final result = await showDialog<(String, String)?>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(category == null ? 'Add category' : 'Edit category'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Name (English)'),
            ),
            const SizedBox(height: 8),
            // The same icons customers see on the home screen.
            StatefulBuilder(
              builder: (context, setIcon) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final key in CategoryModel.iconKeys)
                    ChoiceChip(
                      label: Icon(CategoryModel.iconFor(key), size: 20),
                      tooltip: key,
                      selected: icon == key,
                      onSelected: (_) => setIcon(() => icon = key),
                    ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (name.text.trim(), icon)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    if (result == null || result.$1.length < 2 || result.$2.isEmpty) return;
    try {
      if (category == null) {
        await AdminApi.instance.createCategory(
          name: result.$1,
          iconName: result.$2,
        );
      } else {
        await AdminApi.instance.updateCategory(
          AdminCategory(
            id: category.id,
            name: result.$1,
            iconName: result.$2,
            businessCount: category.businessCount,
            isActive: category.isActive,
          ),
        );
      }
      _reload();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _toggle(AdminCategory category) async {
    final next = !category.isActive;
    if (!next) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Disable category?'),
          content: Text(
            '${category.name} will disappear from customer category discovery.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Disable'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await AdminApi.instance.updateCategory(
        AdminCategory(
          id: category.id,
          name: category.name,
          iconName: category.iconName,
          businessCount: category.businessCount,
          isActive: next,
        ),
      );
      _reload();
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: BotaAppBar(
      title: 'Categories',
      actions: [
        IconButton(
          tooltip: 'Add category',
          onPressed: () => _edit(),
          icon: const Icon(BotaIcons.plus),
        ),
      ],
    ),
    body: FutureBuilder<List<AdminCategory>>(
      future: _categories,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return AdminLoadError(
            message: snapshot.error is ApiException
                ? (snapshot.error as ApiException).message
                : 'Could not load categories.',
            onRetry: _reload,
          );
        }
        final rows = snapshot.data!;
        if (rows.isEmpty) {
          return const AdminEmptyState(
            message: 'No categories have been created.',
            icon: BotaIcons.tagFill,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final category = rows[index];
            return AdminCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      CategoryModel.iconFor(category.iconName),
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${category.businessCount} businesses',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdminStatusBadge.custom(
                    category.isActive ? 'Active' : 'Disabled',
                    category.isActive
                        ? AdminBadgeStyle.success
                        : AdminBadgeStyle.neutral,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Category actions',
                    onSelected: (value) =>
                        value == 'edit' ? _edit(category) : _toggle(category),
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(category.isActive ? 'Disable' : 'Enable'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}
