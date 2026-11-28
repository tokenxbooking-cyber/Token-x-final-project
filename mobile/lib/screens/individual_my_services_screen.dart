import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../data/individual_provider_data.dart';
import '../services/insforge_repository.dart';
import '../services/auth_service.dart';
import '../services/local_storage_helper.dart';
import '../globals.dart';

class IndividualMyServicesScreen extends StatefulWidget {
  final String? providerId;

  const IndividualMyServicesScreen({super.key, this.providerId});

  @override
  State<IndividualMyServicesScreen> createState() =>
      _IndividualMyServicesScreenState();
}

class _IndividualMyServicesScreenState
    extends State<IndividualMyServicesScreen> {
  List<IndividualProviderServiceModel> _services = [];
  bool _isLoading = true;
  String? _targetProviderId;
  String? _category;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  Future<void> _loadServices() async {
    setState(() => _isLoading = true);
    try {
      Map<String, dynamic>? prov;
      if (widget.providerId != null && widget.providerId!.isNotEmpty) {
        prov = await ProviderRepository().getById(widget.providerId!);
        prov ??= await ProviderRepository().getByProfileId(widget.providerId!);
      }
      if (prov == null) {
        final user = AuthService.currentUser;
        if (user != null) {
          prov = await ProviderRepository().getByProfileId(user.id);
        }
      }
      if (prov == null && userEmail.isNotEmpty) {
        prov = await ProviderRepository().getByProfileId(userEmail, email: userEmail);
      }
      if (prov == null) {
        prov = await ProviderRepository().getById(kDevProviderId);
      }

      final activePid = prov?['id']?.toString() ?? widget.providerId ?? kDevProviderId;
      _targetProviderId = activePid;

      if (prov != null) {
        _category = prov['category'] as String?;
        final rawServices = prov['services'];
        if (rawServices is List && rawServices.isNotEmpty) {
          _services = rawServices.map((item) {
            final m = Map<String, dynamic>.from(item as Map);
            final name = m['name']?.toString() ?? 'Service';
            final fee = (m['fee'] ?? m['price'] ?? prov!['fee'] ?? 0).toDouble();
            final desc = m['description']?.toString() ?? '';
            final dur = (m['duration'] ?? m['duration_minutes'] ?? 30) is int
                ? (m['duration'] ?? m['duration_minutes'] ?? 30) as int
                : int.tryParse(m['duration']?.toString() ?? '30') ?? 30;
            final isAvail = m['is_available'] ?? m['isAvailable'] ?? true;
            final img = m['image_url']?.toString() ?? m['imageUrl']?.toString() ?? '';
            return IndividualProviderServiceModel(
              id: m['id']?.toString() ?? 'ips_${name.hashCode}',
              name: name,
              description: desc,
              price: fee,
              durationMinutes: dur,
              isAvailable: isAvail is bool ? isAvail : true,
              imageUrl: img,
              icon: Icons.design_services_outlined,
              color: const Color(0xFF0052CC),
            );
          }).toList();
        } else {
          // Check local cache if network/DB returned empty
          final cached = await LocalStorageHelper.getString('cached_services_$activePid');
          if (cached != null && cached.isNotEmpty) {
            try {
              final List decoded = jsonDecode(cached);
              _services = decoded.map((item) {
                final m = Map<String, dynamic>.from(item as Map);
                return IndividualProviderServiceModel(
                  id: m['id']?.toString() ?? 'ips_${DateTime.now().millisecondsSinceEpoch}',
                  name: m['name']?.toString() ?? 'Service',
                  description: m['description']?.toString() ?? '',
                  price: (m['fee'] ?? m['price'] ?? 300).toDouble(),
                  durationMinutes: (m['duration'] ?? 30) is int ? (m['duration'] ?? 30) as int : 30,
                  isAvailable: m['is_available'] ?? true,
                  imageUrl: m['image_url']?.toString() ?? '',
                  icon: Icons.design_services_outlined,
                  color: const Color(0xFF0052CC),
                );
              }).toList();
            } catch (_) {}
          }

          if (_services.isEmpty) {
            // If none found in DB or cache, initialize with baseline service from registration
            final defaultFee = (prov['fee'] != null ? (prov['fee'] as num).toDouble() : 300.0);
            final cat = _category ?? 'Professional';
            _services = [
              IndividualProviderServiceModel(
                id: 'ips_${DateTime.now().millisecondsSinceEpoch}',
                name: '$cat Consultation & Service',
                description: 'Standard on-demand $cat service and inspection.',
                price: defaultFee > 0 ? defaultFee : 300.0,
                durationMinutes: 30,
                isAvailable: true,
                imageUrl: '',
                icon: Icons.design_services_outlined,
                color: const Color(0xFF0052CC),
              ),
            ];
            await _saveServicesToDb();
          }
        }
      } else {
        _services = [];
      }
    } catch (e) {
      debugPrint('Error loading services: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveServicesToDb() async {
    final pid = _targetProviderId ?? widget.providerId ?? kDevProviderId;
    if (pid.isEmpty) return;
    try {
      final payload = _services.map((s) => {
        'id': s.id,
        'name': s.name,
        'description': s.description,
        'fee': s.price,
        'price': s.price,
        'duration': s.durationMinutes,
        'is_available': s.isAvailable,
        'image_url': s.imageUrl,
      }).toList();

      await ProviderRepository().updateProvider(pid, {
        'services': payload,
      });
      // Cache locally for instant loading upon revisit
      await LocalStorageHelper.setString('cached_services_$pid', jsonEncode(payload));
    } catch (e) {
      debugPrint('Error saving services to DB: $e');
    }
  }

  void _toggleAvailability(int index) async {
    setState(() {
      final s = _services[index];
      _services[index] = IndividualProviderServiceModel(
        id: s.id,
        name: s.name,
        description: s.description,
        price: s.price,
        durationMinutes: s.durationMinutes,
        isAvailable: !s.isAvailable,
        imageUrl: s.imageUrl,
        icon: s.icon,
        color: s.color,
      );
    });
    await _saveServicesToDb();
  }

  void _deleteService(int index) async {
    final deleted = _services[index];
    setState(() {
      _services.removeAt(index);
    });
    await _saveServicesToDb();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${deleted.name} deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            setState(() {
              _services.insert(index, deleted);
            });
            await _saveServicesToDb();
          },
        ),
      ),
    );
  }

  void _duplicateService(int index) async {
    final s = _services[index];
    final copy = IndividualProviderServiceModel(
      id: 'ips_${DateTime.now().millisecondsSinceEpoch}',
      name: '${s.name} (Copy)',
      description: s.description,
      price: s.price,
      durationMinutes: s.durationMinutes,
      isAvailable: s.isAvailable,
      imageUrl: s.imageUrl,
      icon: s.icon,
      color: s.color,
    );
    setState(() {
      _services.insert(index + 1, copy);
    });
    await _saveServicesToDb();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Duplicated ${s.name}')),
    );
  }

  void _showAddEditServiceSheet({IndividualProviderServiceModel? service, int? index}) {
    final nameCtrl = TextEditingController(text: service?.name ?? '');
    final priceCtrl =
        TextEditingController(text: service != null ? '${service.price.toInt()}' : '');
    final durationCtrl = TextEditingController(
        text: service != null ? '${service.durationMinutes}' : '30');
    final descCtrl = TextEditingController(text: service?.description ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    service == null ? 'Add New Service' : 'Edit Service',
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
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Service Name *',
                  hintText: 'e.g., Full Home Wiring Inspection',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Price (₹) *',
                        hintText: 'e.g., 350',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: durationCtrl,
                      keyboardType: TextInputType.number,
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
                controller: descCtrl,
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
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter service name')),
                      );
                      return;
                    }
                    final price = double.tryParse(priceCtrl.text) ?? 0.0;
                    final duration = int.tryParse(durationCtrl.text) ?? 30;

                    setState(() {
                      if (service != null && index != null) {
                        _services[index] = IndividualProviderServiceModel(
                          id: service.id,
                          name: nameCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          price: price,
                          durationMinutes: duration,
                          isAvailable: service.isAvailable,
                          imageUrl: service.imageUrl,
                          icon: service.icon,
                          color: service.color,
                        );
                      } else {
                        _services.add(
                          IndividualProviderServiceModel(
                            id: 'ips_${DateTime.now().millisecondsSinceEpoch}',
                            name: nameCtrl.text.trim(),
                            description: descCtrl.text.trim(),
                            price: price,
                            durationMinutes: duration,
                            isAvailable: true,
                            imageUrl: '',
                            icon: Icons.design_services_outlined,
                            color: const Color(0xFF0052CC),
                          ),
                        );
                      }
                    });
                    final navigator = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    await _saveServicesToDb();
                    if (!mounted) return;
                    navigator.pop();
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          service == null ? '✅ Service added and saved!' : '✅ Service updated!',
                        ),
                        backgroundColor: const Color(0xFF059669),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF001F5C),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    service == null ? 'Save Service' : 'Update Service',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'My Services',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _services.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.design_services_outlined,
                            size: 64, color: Color(0xFF737685)),
                        const SizedBox(height: 16),
                        Text(
                          'No services added yet',
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap "+ Add Service" below to list the individual services and pricing you offer to customers.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: const Color(0xFF737685),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _services.length,
                  itemBuilder: (context, index) {
                    final s = _services[index];
                    return _buildServiceCard(s, index).animate().fadeIn(
                          duration: 250.ms,
                          delay: Duration(milliseconds: index * 40),
                        );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddEditServiceSheet(),
        backgroundColor: const Color(0xFF001F5C),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(
          'Add Service',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildServiceCard(IndividualProviderServiceModel s, int index) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E2E1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF001F5C).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.handyman_outlined,
                      color: Color(0xFF001F5C), size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              s.name,
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: const Color(0xFF1B1C1C),
                              ),
                            ),
                          ),
                          Text(
                            s.price == 0 ? 'Free' : '₹${s.price.toInt()}',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF0052CC),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.schedule,
                              size: 13, color: Color(0xFF737685)),
                          const SizedBox(width: 4),
                          Text(
                            '${s.durationMinutes} mins',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                      if (s.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          s.description,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: const Color(0xFF737685),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: Color(0xFFE4E2E1), height: 1),

          // Bottom Bar (Availability toggle + Edit / Delete / Duplicate)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      s.isAvailable ? 'Available' : 'Unavailable',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: s.isAvailable
                            ? const Color(0xFF059669)
                            : const Color(0xFFBA1A1A),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Switch(
                      value: s.isAvailable,
                      activeColor: const Color(0xFF059669),
                      onChanged: (val) => _toggleAvailability(index),
                    ),
                  ],
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined,
                          size: 18, color: Color(0xFF0052CC)),
                      onPressed: () =>
                          _showAddEditServiceSheet(service: s, index: index),
                      tooltip: 'Edit',
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_outlined,
                          size: 18, color: Color(0xFF737685)),
                      onPressed: () => _duplicateService(index),
                      tooltip: 'Duplicate',
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          size: 18, color: Color(0xFFBA1A1A)),
                      onPressed: () => _deleteService(index),
                      tooltip: 'Delete',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
