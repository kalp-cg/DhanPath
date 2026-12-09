import 'package:flutter/material.dart';
import '../services/category_service.dart';

class ManageCategoriesScreen extends StatefulWidget {
  const ManageCategoriesScreen({super.key});

  @override
  State<ManageCategoriesScreen> createState() => _ManageCategoriesScreenState();
}

class _ManageCategoriesScreenState extends State<ManageCategoriesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final CategoryService _categoryService = CategoryService();

  List<CategoryModel> _expenseCategories = [];
  List<CategoryModel> _incomeCategories = [];
  bool _isLoading = true;

  static const canvasBg = Color(0xFFF5F2EB);
  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadCategories();
  }

  Future<void> _loadCategories() async {
    setState(() => _isLoading = true);
    final expenses = await _categoryService.getCategories('expense');
    final income = await _categoryService.getCategories('income');

    if (mounted) {
      setState(() {
        _expenseCategories = expenses;
        _incomeCategories = income;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: canvasBg,
      appBar: AppBar(
        title: const Text(
          'Categories',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: textDark,
          ),
        ),
        backgroundColor: canvasBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: heroGreen, size: 26),
            onPressed: _showAddCategoryDialog,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: borderColor, width: 1.0),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: heroGreen,
              unselectedLabelColor: textMuted,
              indicatorColor: heroGreen,
              indicatorWeight: 3,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: 0.5,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              tabs: const [
                Tab(text: 'EXPENSES'),
                Tab(text: 'INCOME'),
              ],
            ),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: heroGreen))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildCategoryList(_expenseCategories),
                _buildCategoryList(_incomeCategories),
              ],
            ),
    );
  }

  Widget _buildCategoryList(List<CategoryModel> categories) {
    if (categories.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.category_outlined, size: 48, color: textMuted),
            const SizedBox(height: 12),
            const Text(
              'No categories found',
              style: TextStyle(color: textMuted, fontSize: 14),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _showAddCategoryDialog,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('ADD CATEGORY'),
              style: ElevatedButton.styleFrom(
                backgroundColor: heroGreen,
                foregroundColor: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: cardBg,
            border: Border.all(color: borderColor, width: 1.0),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 4,
            ),
            leading: Container(
              width: 40,
              height: 40,
              color: sageTint,
              child: Icon(
                _getIconData(category.icon),
                color: heroGreen,
                size: 20,
              ),
            ),
            title: Text(
              category.name,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: textDark,
              ),
            ),
            trailing: category.isDefault
                ? const Text(
                    'DEFAULT',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: textMuted,
                      letterSpacing: 0.5,
                    ),
                  )
                : IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                    onPressed: () => _deleteCategory(category),
                  ),
          ),
        );
      },
    );
  }

  void _showAddCategoryDialog() {
    showDialog(
      context: context,
      builder: (context) => AddCategoryDialog(
        initialType: _tabController.index == 0 ? 'expense' : 'income',
        onAdded: _loadCategories,
      ),
    );
  }

  Future<void> _deleteCategory(CategoryModel category) async {
    if (category.id == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        backgroundColor: cardBg,
        title: const Text(
          'DELETE CATEGORY',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: Color(0xFFDC2626),
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${category.name}"?',
          style: const TextStyle(color: textDark, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(
              'CANCEL',
              style: TextStyle(color: textMuted, fontWeight: FontWeight.w700),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'DELETE',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _categoryService.deleteCategory(category.id!);
      _loadCategories();
    }
  }

  IconData _getIconData(String name) {
    switch (name) {
      case 'fastfood':
        return Icons.fastfood;
      case 'directions_bus':
        return Icons.directions_bus;
      case 'shopping_bag':
        return Icons.shopping_bag;
      case 'movie':
        return Icons.movie;
      case 'receipt':
        return Icons.receipt;
      case 'medical_services':
        return Icons.medical_services;
      case 'attach_money':
        return Icons.attach_money;
      case 'trending_up':
        return Icons.trending_up;
      case 'home':
        return Icons.home;
      case 'school':
        return Icons.school;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'pets':
        return Icons.pets;
      default:
        return Icons.category;
    }
  }
}

class AddCategoryDialog extends StatefulWidget {
  final String initialType;
  final VoidCallback onAdded;

  const AddCategoryDialog({
    super.key,
    required this.initialType,
    required this.onAdded,
  });

  @override
  State<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<AddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String _selectedIcon = 'fastfood';
  String _type = 'expense';

  static const cardBg = Color(0xFFFBFAF6);
  static const heroGreen = Color(0xFF14532D);
  static const textDark = Color(0xFF1C1917);
  static const textMuted = Color(0xFF66605B);
  static const borderColor = Color(0xFFD9D3C5);
  static const sageTint = Color(0xFFDEE7DF);

  final List<String> _icons = [
    'fastfood',
    'directions_bus',
    'shopping_bag',
    'movie',
    'receipt',
    'medical_services',
    'home',
    'school',
    'fitness_center',
    'pets',
    'flight',
    'restaurant',
    'sports_esports',
    'child_care',
    'build',
  ];

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      backgroundColor: cardBg,
      title: const Text(
        'NEW CATEGORY',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: heroGreen,
        ),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameController,
                style: const TextStyle(color: textDark),
                decoration: const InputDecoration(
                  labelText: 'Name',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                validator: (val) =>
                    val == null || val.isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: _type,
                dropdownColor: cardBg,
                decoration: const InputDecoration(
                  labelText: 'Type',
                  labelStyle: TextStyle(color: textMuted),
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.zero,
                    borderSide: BorderSide(color: heroGreen),
                  ),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'expense',
                    child: Text('Expense', style: TextStyle(color: textDark)),
                  ),
                  DropdownMenuItem(
                    value: 'income',
                    child: Text('Income', style: TextStyle(color: textDark)),
                  ),
                ],
                onChanged: (val) => setState(() => _type = val!),
              ),
              const SizedBox(height: 16),
              const Text(
                'SELECT ICON',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _icons.map((icon) {
                  final isSelected = _selectedIcon == icon;
                  return InkWell(
                    onTap: () => setState(() => _selectedIcon = icon),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected ? heroGreen : sageTint,
                        border: Border.all(
                          color: isSelected ? heroGreen : borderColor,
                          width: 1.0,
                        ),
                      ),
                      child: Icon(
                        _getIconData(icon),
                        color: isSelected ? Colors.white : heroGreen,
                        size: 20,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'CANCEL',
            style: TextStyle(color: textMuted, fontWeight: FontWeight.w700),
          ),
        ),
        ElevatedButton(
          onPressed: _saveCategory,
          style: ElevatedButton.styleFrom(
            backgroundColor: heroGreen,
            foregroundColor: Colors.white,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.zero,
            ),
          ),
          child: const Text(
            'SAVE CATEGORY',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Future<void> _saveCategory() async {
    if (_formKey.currentState!.validate()) {
      final category = CategoryModel(
        name: _nameController.text,
        icon: _selectedIcon,
        color: '0xFF14532D',
        type: _type,
      );

      await CategoryService().addCategory(category);
      widget.onAdded();
      if (mounted) Navigator.pop(context);
    }
  }

  IconData _getIconData(String name) {
    switch (name) {
      case 'fastfood':
        return Icons.fastfood;
      case 'directions_bus':
        return Icons.directions_bus;
      case 'shopping_bag':
        return Icons.shopping_bag;
      case 'movie':
        return Icons.movie;
      case 'receipt':
        return Icons.receipt;
      case 'medical_services':
        return Icons.medical_services;
      case 'attach_money':
        return Icons.attach_money;
      case 'trending_up':
        return Icons.trending_up;
      case 'home':
        return Icons.home;
      case 'school':
        return Icons.school;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'pets':
        return Icons.pets;
      case 'flight':
        return Icons.flight;
      case 'restaurant':
        return Icons.restaurant;
      case 'sports_esports':
        return Icons.sports_esports;
      case 'child_care':
        return Icons.child_care;
      case 'build':
        return Icons.build;
      default:
        return Icons.category;
    }
  }
}
