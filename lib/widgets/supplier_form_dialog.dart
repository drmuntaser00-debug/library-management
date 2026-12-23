import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../l10n/saas_strings.dart';
import '../models/supplier.dart';
import '../theme/app_spacing.dart';

/// البيانات المدخلة من نموذج المورد.
class SupplierDraft {
  const SupplierDraft({
    required this.name,
    this.phone,
    this.email,
    this.address,
    this.notes,
  });

  final String name;
  final String? phone;
  final String? email;
  final String? address;
  final String? notes;
}

/// نموذج إضافة/تعديل مورد. يرجع [SupplierDraft] أو null عند الإلغاء.
class SupplierFormDialog extends StatefulWidget {
  const SupplierFormDialog({super.key, this.supplier});

  final Supplier? supplier;

  @override
  State<SupplierFormDialog> createState() => _SupplierFormDialogState();
}

class _SupplierFormDialogState extends State<SupplierFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _address;
  late final TextEditingController _notes;

  @override
  void initState() {
    super.initState();
    final s = widget.supplier;
    _name = TextEditingController(text: s?.name ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _email = TextEditingController(text: s?.email ?? '');
    _address = TextEditingController(text: s?.address ?? '');
    _notes = TextEditingController(text: s?.notes ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      SupplierDraft(
        name: name,
        phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        email: _email.text.trim().isEmpty ? null : _email.text.trim(),
        address: _address.text.trim().isEmpty ? null : _address.text.trim(),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.s;
    final editing = widget.supplier != null;
    return AlertDialog(
      title: Text(saasText(strings, editing ? 'supplier_edit' : 'supplier_add')),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: saasText(strings, 'supplier_name')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: strings.t('phone')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(labelText: strings.t('email_optional')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _address,
                decoration: InputDecoration(labelText: strings.t('branch_address')),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _notes,
                maxLines: 2,
                decoration: InputDecoration(labelText: strings.t('notes')),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(strings.t('cancel')),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(strings.t('save')),
        ),
      ],
    );
  }
}
