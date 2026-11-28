import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:permission_handler/permission_handler.dart';

import '../globals.dart' as g;
import '../models/location_search_result.dart';
import '../services/address_suggestions_service.dart';
import '../services/permissions_service.dart';

/// Text field with debounced address search and a floating popup card
/// listing similar matching addresses for one-tap auto-fill.
class AddressAutocompleteField extends StatefulWidget {
  final TextEditingController? controller;
  final String label;
  final String hint;
  final IconData icon;
  final int maxLines;
  final void Function(LocationSearchResult result) onPlaceSelected;
  final ValueChanged<String>? onChanged;

  const AddressAutocompleteField({
    super.key,
    this.controller,
    this.label = 'Address',
    this.hint = 'Search street, area, landmark or PIN...',
    this.icon = Icons.location_on_outlined,
    this.maxLines = 1,
    required this.onPlaceSelected,
    this.onChanged,
  });

  @override
  State<AddressAutocompleteField> createState() =>
      _AddressAutocompleteFieldState();
}

class _AddressAutocompleteFieldState extends State<AddressAutocompleteField> {
  late final TextEditingController _ctrl;
  late final bool _ownsController;
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  Timer? _debounce;
  List<LocationSearchResult> _suggestions = [];
  bool _isSearching = false;
  bool _suppressNextSearch = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _ctrl = widget.controller ?? TextEditingController();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _removeOverlay();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    if (_ownsController) {
      _ctrl.dispose();
    }
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted && !_focusNode.hasFocus) {
          _removeOverlay();
        }
      });
    }
  }

  void _onTextChanged(String val) {
    widget.onChanged?.call(val);
    if (_suppressNextSearch) {
      _suppressNextSearch = false;
      return;
    }

    _debounce?.cancel();
    if (val.trim().length < 2) {
      _suggestions = [];
      _isSearching = false;
      _removeOverlay();
      setState(() {});
      return;
    }

    setState(() => _isSearching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final results = await AddressSuggestionsService.instance.search(val);
      if (!mounted) return;
      setState(() {
        _suggestions = results;
        _isSearching = false;
      });
      if (_focusNode.hasFocus && results.isNotEmpty) {
        _showOverlay();
      } else {
        _removeOverlay();
      }
    });
  }

  void _showOverlay() {
    _removeOverlay();
    final renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !mounted) return;
    final width = renderBox.size.width;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) => Positioned(
        width: width,
        child: CompositedTransformFollower(
          link: _layerLink,
          showWhenUnlinked: false,
          offset: Offset(0, renderBox.size.height + 6),
          child: Material(
            elevation: 10,
            borderRadius: BorderRadius.circular(14),
            color: Colors.white,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(vertical: 6),
                shrinkWrap: true,
                itemCount: _suggestions.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: Color(0xFFF0EDED)),
                itemBuilder: (context, index) {
                  final item = _suggestions[index];
                  return InkWell(
                    onTap: () {
                      _suppressNextSearch = true;
                      _ctrl.text = item.formattedStreet;
                      _removeOverlay();
                      _focusNode.unfocus();
                      widget.onPlaceSelected(item);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(Icons.location_on,
                                size: 18, color: Color(0xFF0052CC)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.shortName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1B1C1C),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.displayName,
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: const Color(0xFF737685),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    Overlay.of(context, rootOverlay: true).insert(_overlayEntry!);
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: TextFormField(
        controller: _ctrl,
        focusNode: _focusNode,
        maxLines: widget.maxLines,
        onChanged: _onTextChanged,
        style: GoogleFonts.poppins(
          fontSize: 14,
          color: const Color(0xFF1B1C1C),
        ),
        decoration: InputDecoration(
          labelText: widget.label.isNotEmpty ? widget.label : null,
          hintText: widget.hint,
          hintStyle: GoogleFonts.poppins(
            fontSize: 13,
            color: const Color(0xFF9CA3AF),
          ),
          prefixIcon: Icon(widget.icon, color: const Color(0xFF0052CC)),
          suffixIcon: _isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : (_ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _ctrl.clear();
                        _suggestions = [];
                        _removeOverlay();
                        widget.onChanged?.call('');
                        setState(() {});
                      },
                    )
                  : null),
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF0052CC), width: 1.5),
          ),
        ),
      ),
    );
  }
}

/// Opens a modal bottom sheet allowing the user to pick their current GPS
/// location, search & auto-complete any address (e.g., to book for another person
/// or different address), or choose from saved addresses.
Future<LocationSearchResult?> showAddressPickerSheet(
  BuildContext context, {
  String title = 'Select Location or Address',
  bool saveToCustomerAddressesOption = true,
}) {
  return showModalBottomSheet<LocationSearchResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AddressPickerSheetContent(
      title: title,
      saveToCustomerAddressesOption: saveToCustomerAddressesOption,
    ),
  );
}

class _AddressPickerSheetContent extends StatefulWidget {
  final String title;
  final bool saveToCustomerAddressesOption;

  const _AddressPickerSheetContent({
    required this.title,
    required this.saveToCustomerAddressesOption,
  });

  @override
  State<_AddressPickerSheetContent> createState() =>
      _AddressPickerSheetContentState();
}

class _AddressPickerSheetContentState
    extends State<_AddressPickerSheetContent> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  List<LocationSearchResult> _results = [];
  bool _searching = false;
  bool _loadingGps = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    _debounce?.cancel();
    if (val.trim().length < 2) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final list = await AddressSuggestionsService.instance.search(val);
      if (!mounted) return;
      setState(() {
        _results = list;
        _searching = false;
      });
    });
  }

  Future<void> _useCurrentGps() async {
    setState(() => _loadingGps = true);
    final status =
        await AppPermissionsService.instance.requestLocationPermission();
    if (!status.isGranted && !status.isLimited) {
      setState(() => _loadingGps = false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
              'Location permission is required to detect your current address.'),
          action: status.isPermanentlyDenied
              ? SnackBarAction(
                  label: 'Settings',
                  onPressed: () =>
                      AppPermissionsService.instance.openDeviceSettings(),
                )
              : null,
        ),
      );
      return;
    }

    final res = await AddressSuggestionsService.instance
        .resolveAndSyncCurrentGps(forceUseGps: true);
    if (!mounted) return;
    setState(() => _loadingGps = false);
    if (res != null) {
      Navigator.pop(context, res);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not fetch GPS location right now. Try searching your address.'),
        ),
      );
    }
  }

  void _selectResult(LocationSearchResult res) {
    final short = res.city != null && res.city!.isNotEmpty && res.shortName != res.city
        ? '${res.shortName}, ${res.city}'
        : res.shortName;
    g.setActiveSearchLocation(
      lat: res.latitude,
      lng: res.longitude,
      address: res.displayName,
      shortLabel: short,
      isCustom: true,
    );
    Navigator.pop(context, res);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      padding: EdgeInsets.fromLTRB(16, 12, 16, bottomInset + 16),
      decoration: const BoxDecoration(
        color: Color(0xFFFBF9F8),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFD1D5DB),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: GoogleFonts.poppins(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1B1C1C),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Color(0xFF737685)),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Search box
          TextField(
            controller: _searchCtrl,
            autofocus: false,
            onChanged: _onQueryChanged,
            style: GoogleFonts.poppins(fontSize: 14, color: const Color(0xFF1B1C1C)),
            decoration: InputDecoration(
              hintText: 'Search area, street, landmark, or city...',
              hintStyle: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF737685)),
              prefixIcon: const Icon(Icons.search, color: Color(0xFF0052CC)),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _results = []);
                          },
                        )
                      : null),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE4E2E1)),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Use current GPS button
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              onTap: _loadingGps ? null : _useCurrentGps,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: const Color(0xFF0052CC).withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: _loadingGps
                          ? const Padding(
                              padding: EdgeInsets.all(9),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location,
                              color: Color(0xFF0052CC), size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Use current GPS location',
                            style: GoogleFonts.poppins(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0052CC),
                            ),
                          ),
                          Text(
                            'Show providers within 15 km of your live location',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: const Color(0xFF737685),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Color(0xFF0052CC)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Matching suggestions OR saved addresses
          Expanded(
            child: _searchCtrl.text.trim().length >= 2
                ? _buildSearchResultsList()
                : _buildSavedAddressesList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResultsList() {
    if (_searching && _results.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_results.isEmpty) {
      return Center(
        child: Text(
          'No matching addresses found.\nTry typing a nearby landmark, street, or city.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 13, color: const Color(0xFF737685)),
        ),
      );
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, index) {
        final item = _results[index];
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => _selectResult(item),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.location_on_outlined,
                      color: Color(0xFF0052CC), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.shortName,
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1B1C1C),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.displayName,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: const Color(0xFF737685),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSavedAddressesList() {
    if (g.userSavedAddresses.isEmpty) {
      return Center(
        child: Text(
          'Type any street, locality, or PIN above to search\nand book providers around that address.',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(fontSize: 12.5, color: const Color(0xFF737685)),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SAVED ADDRESSES',
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF737685),
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            itemCount: g.userSavedAddresses.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final saved = g.userSavedAddresses[index];
              final label = saved['label'] ?? 'Saved';
              final address = saved['address'] ?? '';
              final lat = double.tryParse(saved['lat'] ?? '') ?? 21.2514;
              final lng = double.tryParse(saved['lng'] ?? '') ?? 81.6296;
              return Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => _selectResult(
                    LocationSearchResult(
                      displayName: address,
                      shortName: label,
                      latitude: lat,
                      longitude: lng,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(Icons.bookmark_outline,
                            color: Color(0xFF0052CC), size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1B1C1C),
                                ),
                              ),
                              Text(
                                address,
                                style: GoogleFonts.poppins(
                                  fontSize: 11.5,
                                  color: const Color(0xFF737685),
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

