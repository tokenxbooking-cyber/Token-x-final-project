import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../data/individual_provider_data.dart';

/// Opens a popup modal bottom sheet matching the Profile -> My Services UX so
/// providers can add or edit a service with its own name, price, duration,
/// and description.
Future<IndividualProviderServiceModel?> showAddEditServiceDialog(
  BuildContext context, {
  IndividualProviderServiceModel? existingService,
  String? nameHint,
}) {
  return showModalBottomSheet<IndividualProviderServiceModel>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _AddEditServiceSheetContent(
      existingService: existingService,
      nameHint: nameHint,
    ),
  );
}

class _AddEditServiceSheetContent extends StatefulWidget {
  final IndividualProviderServiceModel? existingService;
  final String? nameHint;

  const _AddEditServiceSheetContent({
    this.existingService,
    this.nameHint,
  });

  @override
  State<_AddEditServiceSheetContent> createState() =>
      _AddEditServiceSheetContentState();
}

class _AddEditServiceSheetContentState
    extends State<_AddEditServiceSheetContent> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _durationCtrl;
  late final TextEditingController _descCtrl;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingService;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _priceCtrl = TextEditingController(
      text: existing != null ? '${existing.price.toInt()}' : '',
    );
    _durationCtrl = TextEditingController(
      text: existing != null && existing.durationMinutes > 0
          ? '${existing.durationMinutes}'
          : '30',
    );
    _descCtrl = TextEditingController(text: existing?.description ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    _durationCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      setState(() => _errorText = 'Please enter service name');
      return;
    }

    final rawPrice = _priceCtrl.text.trim();
    if (rawPrice.isEmpty) {
      setState(() => _errorText = 'Please enter service price (enter 0 if free)');
      return;
    }
    final price = double.tryParse(rawPrice);
    if (price == null || price < 0) {
      setState(() => _errorText = 'Please enter a valid non-negative price');
      return;
    }

    final rawDuration = _durationCtrl.text.trim();
    final duration = rawDuration.isEmpty ? 30 : (int.tryParse(rawDuration) ?? 30);
    final safeDuration = duration > 0 ? duration : 30;

    final existing = widget.existingService;
    final result = IndividualProviderServiceModel(
      id: existing?.id.isNotEmpty == true
          ? existing!.id
          : 'ips_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      description: _descCtrl.text.trim(),
      price: price,
      durationMinutes: safeDuration,
      isAvailable: existing?.isAvailable ?? true,
      imageUrl: existing?.imageUrl ?? '',
      icon: existing?.icon ?? Icons.design_services_outlined,
      color: existing?.color ?? const Color(0xFF0052CC),
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingService != null;
    return Padding(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEdit ? 'Edit Service' : 'Add New Service',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFCDD2)),
                ),
                child: Text(
                  _errorText!,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFB91C1C),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                if (_errorText != null) setState(() => _errorText = null);
              },
              decoration: InputDecoration(
                labelText: 'Service Name *',
                hintText: widget.nameHint ?? 'e.g., Full Haircut & Styling',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) {
                      if (_errorText != null) setState(() => _errorText = null);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Price (₹) *',
                      hintText: 'e.g., 350 (0 if free)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _durationCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Duration (mins)',
                      hintText: '30',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'What is included in this service?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF001F5C),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  isEdit ? 'Update Service' : 'Save Service',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
