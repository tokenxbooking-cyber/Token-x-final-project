import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/coming_soon_dialog.dart';

class _FaqEntry {
  final String question;
  final String answer;

  const _FaqEntry({required this.question, required this.answer});
}

class HelpSupportScreen extends StatefulWidget {
  final Future<bool> Function(Uri uri)? onLaunchUri;

  const HelpSupportScreen({super.key, this.onLaunchUri});

  static const String supportEmail = 'tokenxbooking@gmail.com';
  static const String supportPhoneDisplay = '+91 6261666547';
  static const String supportWhatsAppDigits = '916261666547';

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  static const List<_FaqEntry> _faqs = [
    _FaqEntry(
      question: 'How do I join a queue?',
      answer:
          'Open Home or Search, choose a nearby Doctor, Clinic, Diagnostic Lab, or Salon, pick your service and preferred time slot, and confirm your booking. You will get an instant digital token and live queue updates under Bookings.',
    ),
    _FaqEntry(
      question: 'How to cancel my booking?',
      answer:
          'Go to the Bookings tab from the bottom navigation bar, tap your upcoming booking, and choose Cancel Booking or Reschedule. Cancelling immediately frees up the slot for other customers.',
    ),
    _FaqEntry(
      question: 'What happens if I miss my token?',
      answer:
          'If your turn passes before you arrive, the provider may mark your token as skipped or postponed. Open Booking Details or speak with the reception counter for the next available slot, or create a new booking.',
    ),
    _FaqEntry(
      question: 'How do I contact TokenX support?',
      answer:
          'Tap Email Support below to compose an email to tokenxbooking@gmail.com, or tap WhatsApp / Phone Support (+91 6261666547) to chat with our team directly on WhatsApp.',
    ),
  ];

  final TextEditingController _searchCtrl = TextEditingController();
  final Set<int> _expandedIndices = {};
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<bool> _launchExternal(Uri uri) async {
    if (widget.onLaunchUri != null) {
      return widget.onLaunchUri!(uri);
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copyFallback(String value, String message) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openEmailSupport() async {
    final mailtoUri = Uri(
      scheme: 'mailto',
      path: HelpSupportScreen.supportEmail,
      query: 'subject=${Uri.encodeComponent('TokenX App Support')}',
    );
    try {
      final launched = await _launchExternal(mailtoUri);
      if (launched) return;
    } catch (_) {}
    await _copyFallback(
      HelpSupportScreen.supportEmail,
      'Could not open mail app. Email copied: ${HelpSupportScreen.supportEmail}',
    );
  }

  Future<void> _openWhatsAppSupport() async {
    final msg = Uri.encodeComponent('Hi TokenX Team, I need help with TokenX.');
    final waHttps = Uri.parse(
      'https://wa.me/${HelpSupportScreen.supportWhatsAppDigits}?text=$msg',
    );
    final waScheme = Uri.parse(
      'whatsapp://send?phone=${HelpSupportScreen.supportWhatsAppDigits}&text=$msg',
    );
    try {
      if (await _launchExternal(waHttps)) return;
    } catch (_) {}
    try {
      if (await _launchExternal(waScheme)) return;
    } catch (_) {}
    await _copyFallback(
      HelpSupportScreen.supportPhoneDisplay,
      'Could not open WhatsApp. Number copied: ${HelpSupportScreen.supportPhoneDisplay}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchQuery.trim().toLowerCase();
    final visibleFaqs = _faqs.asMap().entries.where((entry) {
      if (query.isEmpty) return true;
      return entry.value.question.toLowerCase().contains(query) ||
          entry.value.answer.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFBF9F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFF001F5C),
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Help & Support',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search Help
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFC3C6D6)),
              ),
              child: Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: Icon(Icons.search, color: Color(0xFF737685)),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText: 'Search help topics...',
                        hintStyle: GoogleFonts.poppins(
                          color: const Color(0xFF737685),
                          fontSize: 16,
                        ),
                        border: InputBorder.none,
                      ),
                      style: GoogleFonts.poppins(
                        color: const Color(0xFF1B1C1C),
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18, color: Color(0xFF737685)),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // FAQ Section
            Text(
              'Frequently Asked Questions',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 16),
            if (visibleFaqs.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE4E2E1)),
                ),
                child: Text(
                  'No matching help topics found. You can contact us directly below via Email or WhatsApp.',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: const Color(0xFF737685),
                  ),
                ),
              )
            else
              ...visibleFaqs.map((entry) => _buildFaqItem(entry.key, entry.value)),

            const SizedBox(height: 32),

            // Contact Options
            Text(
              'Contact Us',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B1C1C),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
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
                  _buildContactItem(
                    icon: Icons.chat_bubble_outline,
                    iconBgColor: const Color(0xFFF3F4F6),
                    iconColor: const Color(0xFF6B7280),
                    title: 'Live Chat',
                    subtitle: 'Real-time chat support is coming soon',
                    trailing: const ComingSoonBadge(),
                    onTap: () => showComingSoonDialog(
                      context,
                      categoryName: 'Live Chat',
                      customMessage:
                          'In-app Live Chat support is coming soon!\n\nUntil then, reach us anytime via Email (tokenxbooking@gmail.com) or WhatsApp (+91 6261666547).',
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE4E2E1)),
                  _buildContactItem(
                    icon: Icons.email_outlined,
                    iconBgColor: const Color(0xFFE3F2FD),
                    iconColor: const Color(0xFF0052CC),
                    title: 'Email Support',
                    subtitle: HelpSupportScreen.supportEmail,
                    onTap: _openEmailSupport,
                  ),
                  const Divider(height: 1, color: Color(0xFFE4E2E1)),
                  _buildContactItem(
                    icon: Icons.chat_rounded,
                    iconBgColor: const Color(0xFFDCFCE7),
                    iconColor: const Color(0xFF16A34A),
                    title: 'WhatsApp / Phone Support',
                    subtitle: HelpSupportScreen.supportPhoneDisplay,
                    onTap: _openWhatsAppSupport,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFaqItem(int index, _FaqEntry entry) {
    final isExpanded = _expandedIndices.contains(index);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isExpanded ? const Color(0xFF003D9B) : const Color(0xFFE4E2E1),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() {
            if (isExpanded) {
              _expandedIndices.remove(index);
            } else {
              _expandedIndices.add(index);
            }
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      entry.question,
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF1B1C1C),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    isExpanded ? Icons.remove : Icons.add,
                    color: const Color(0xFF003D9B),
                  ),
                ],
              ),
              if (isExpanded) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0xFFF0EDED)),
                const SizedBox(height: 10),
                Text(
                  entry.answer,
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    height: 1.5,
                    color: const Color(0xFF4B5563),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactItem({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconBgColor,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF1B1C1C),
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.poppins(
          fontSize: 12,
          color: const Color(0xFF737685),
        ),
      ),
      trailing: trailing ??
          const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFFC3C6D6)),
      onTap: onTap,
    );
  }
}
