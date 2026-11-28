// lib/widgets/place_autocomplete_field.dart
//
// Address autocomplete field backed by NominatimGeocodingService.
// No Google Maps API key required.
// Debounced (400 ms) — complies with Nominatim's usage policy.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/geocoding_service.dart';
import '../models/location_search_result.dart';

class PlaceAutocompleteField extends StatefulWidget {
  final String label;
  final IconData icon;
  final String? initialValue;
  final Function(String address, double lat, double lng) onPlaceSelected;

  const PlaceAutocompleteField({
    super.key,
    required this.label,
    required this.icon,
    required this.onPlaceSelected,
    this.initialValue,
  });

  @override
  State<PlaceAutocompleteField> createState() => _PlaceAutocompleteFieldState();
}

class _PlaceAutocompleteFieldState extends State<PlaceAutocompleteField> {
  final _geocoder = NominatimGeocodingService.instance;
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<LocationSearchResult> _suggestions = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialValue != null) {
      _controller.text = widget.initialValue!;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().length < 3) {
      setState(() => _suggestions = []);
      return;
    }
    // Debounce: 400 ms — respects Nominatim usage policy
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _fetchSuggestions(query.trim());
    });
  }

  Future<void> _fetchSuggestions(String query) async {
    setState(() => _isLoading = true);
    final results = await _geocoder.search(query);
    if (mounted) {
      setState(() {
        _suggestions = results;
        _isLoading = false;
      });
    }
  }

  void _onSuggestionSelected(LocationSearchResult result) {
    setState(() {
      _controller.text = result.displayName;
      _suggestions = [];
    });
    widget.onPlaceSelected(
        result.displayName, result.latitude, result.longitude);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: GoogleFonts.poppins(
              fontSize: 12, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: _controller,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Start typing to search…',
            prefixIcon: Icon(widget.icon, color: const Color(0xFF737685)),
            suffixIcon: _isLoading
                ? const Padding(
                    padding: EdgeInsets.all(12.0),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
            filled: true,
            fillColor: const Color(0xFFF4F6FA),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: Color(0xFF001F5C), width: 1.5),
            ),
          ),
        ),

        // Suggestions dropdown
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE4E2E1)),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 10,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFFF0EDED)),
              itemBuilder: (context, index) {
                final r = _suggestions[index];
                return ListTile(
                  leading: const Icon(Icons.location_on_outlined,
                      color: Color(0xFF737685)),
                  title: Text(
                    r.shortName,
                    style: GoogleFonts.poppins(
                        fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    r.displayName,
                    style: GoogleFonts.poppins(
                        fontSize: 11, color: const Color(0xFF737685)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => _onSuggestionSelected(r),
                );
              },
            ),
          ),
      ],
    );
  }
}
