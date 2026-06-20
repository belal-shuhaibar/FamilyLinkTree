import 'package:flutter/material.dart';
import '../models/family_member.dart';
import '../theme/app_theme.dart';

class AddEditMemberScreen extends StatefulWidget {
  final FamilyMember? member; // null = add, non-null = edit

  const AddEditMemberScreen({super.key, this.member});

  @override
  State<AddEditMemberScreen> createState() => _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends State<AddEditMemberScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _nameArController;
  late TextEditingController _dobController;
  late TextEditingController _notesController;
  Gender _gender = Gender.male;
  bool _dobUnknown = false;

  bool get _isEditing => widget.member != null;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _nameController = TextEditingController(text: m?.name ?? '');
    _nameArController = TextEditingController(text: m?.nameAr ?? '');
    _dobController = TextEditingController(text: m?.dateOfBirth ?? '');
    _notesController = TextEditingController(text: m?.notes ?? '');
    _gender = m?.gender ?? Gender.male;
    _dobUnknown = m?.dateOfBirth == null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameArController.dispose();
    _dobController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState!.validate()) {
      final action = _isEditing ? 'updated' : 'added';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${_nameController.text} $action successfully'),
          backgroundColor: AppColors.primary,
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Member' : 'Add Member'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('Save',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Avatar preview
            Center(
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 44,
                    backgroundColor: (_gender == Gender.male
                            ? AppColors.maleColor
                            : AppColors.femaleColor)
                        .withOpacity(0.15),
                    child: Text(
                      _nameController.text.isNotEmpty
                          ? _nameController.text.trim()[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: _gender == Gender.male
                            ? AppColors.maleColor
                            : AppColors.femaleColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('Member Preview',
                      style: TextStyle(
                          color: AppColors.textSecondary, fontSize: 12)),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Name in English
            _sectionLabel('Full Name (English) *'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                hintText: 'e.g. Ibrahim Al-Hassan',
                prefixIcon: Icon(Icons.person_outline),
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Name is required' : null,
            ),
            const SizedBox(height: 16),

            // Name in Arabic
            _sectionLabel('Full Name (Arabic) — Optional'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nameArController,
              textDirection: TextDirection.rtl,
              decoration: const InputDecoration(
                hintText: 'إبراهيم الحسن',
                prefixIcon: Icon(Icons.translate),
              ),
            ),
            const SizedBox(height: 16),

            // Gender
            _sectionLabel('Gender *'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _genderOption(Gender.male, 'Male', Icons.male)),
                const SizedBox(width: 12),
                Expanded(
                    child: _genderOption(
                        Gender.female, 'Female', Icons.female)),
              ],
            ),
            const SizedBox(height: 16),

            // Date of birth
            _sectionLabel('Date of Birth'),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _dobUnknown,
                  activeColor: AppColors.primary,
                  onChanged: (val) =>
                      setState(() => _dobUnknown = val ?? false),
                ),
                const Text('Unknown / Not available',
                    style: TextStyle(color: AppColors.textSecondary)),
              ],
            ),
            if (!_dobUnknown) ...[
              TextFormField(
                controller: _dobController,
                readOnly: true,
                decoration: const InputDecoration(
                  hintText: 'YYYY-MM-DD',
                  prefixIcon: Icon(Icons.cake_outlined),
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: DateTime(1980),
                    firstDate: DateTime(1800),
                    lastDate: DateTime.now(),
                    builder: (ctx, child) => Theme(
                      data: Theme.of(ctx).copyWith(
                        colorScheme: ColorScheme.light(
                          primary: AppColors.primary,
                          onPrimary: Colors.white,
                          surface: Colors.white,
                        ),
                      ),
                      child: child!,
                    ),
                  );
                  if (date != null) {
                    _dobController.text =
                        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
                  }
                },
              ),
            ],
            const SizedBox(height: 16),

            // Relationship section
            _sectionLabel('Relationships'),
            const SizedBox(height: 8),
            _relationshipButton(
                Icons.people_outline, 'Set Parent', 'Not assigned'),
            const SizedBox(height: 8),
            _relationshipButton(
                Icons.favorite_outline, 'Set Spouse', 'Not assigned'),
            const SizedBox(height: 16),

            // Notes
            _sectionLabel('Notes — Optional'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Add any notes about this family member...',
                prefixIcon: Padding(
                  padding: EdgeInsets.only(bottom: 40),
                  child: Icon(Icons.notes),
                ),
              ),
            ),
            const SizedBox(height: 32),

            // Save button
            ElevatedButton.icon(
              onPressed: _save,
              icon: Icon(_isEditing ? Icons.save : Icons.person_add),
              label: Text(_isEditing ? 'Save Changes' : 'Add to Family Tree'),
            ),

            if (_isEditing) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _confirmDelete(context),
                icon: const Icon(Icons.delete_outline, color: AppColors.error),
                label: const Text('Remove Member',
                    style: TextStyle(color: AppColors.error)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.error),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }

  Widget _genderOption(Gender value, String label, IconData icon) {
    final selected = _gender == value;
    final color =
        value == Gender.male ? AppColors.maleColor : AppColors.femaleColor;
    return GestureDetector(
      onTap: () => setState(() => _gender = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : AppColors.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: selected ? color : AppColors.textLight),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: selected ? color : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _relationshipButton(
      IconData icon, String label, String currentValue) {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Relationship picker — coming in vertical prototype')),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          fontWeight: FontWeight.w500, fontSize: 14)),
                  Text(currentValue,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppColors.textLight),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Member?'),
        content: const Text(
            'This will permanently remove this member from the family tree.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}
