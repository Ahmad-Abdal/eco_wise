import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config/env_config.dart';

class ChatMessage {
  final String role; 
  final String content;

  const ChatMessage({required this.role, required this.content});
}

class ChatState {
  final List<ChatMessage> messages;
  final bool isLoading;
  final String? errorMessage;

  const ChatState({this.messages = const [], this.isLoading = false, this.errorMessage});

  ChatState copyWith({List<ChatMessage>? messages, bool? isLoading, String? errorMessage}) {
    return ChatState(
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class ChatNotifier extends Notifier<ChatState> {
  @override
  ChatState build() => const ChatState();

  SupabaseClient get supabase => Supabase.instance.client;
  Future<String> buildContext() async {
    final products = await supabase
        .from('products')
        .select('name, category, brand, material, recyclable, reusable, certification, packaging, eco_score, price')
        .limit(200);

    final stores = await supabase
        .from('store_summary')
        .select('name, address, average_rating, rating_count, description')
        .limit(100);

    final productLines = (products as List).map((p) {
      return '- ${p['name']} | category: ${p['category'] ?? '—'} | brand: ${p['brand'] ?? '—'} | '
          'material: ${p['material']} | recyclable: ${p['recyclable']} | reusable: ${p['reusable']} | '
          'certification: ${p['certification']} | packaging: ${p['packaging']} | '
          'eco_score: ${p['eco_score']}/100 | price: Rs. ${p['price']}';
    }).join('\n');

    final storeLines = (stores as List).map((s) {
      final rating = s['average_rating'] != null
          ? '${(s['average_rating'] as num).toStringAsFixed(1)} (${s['rating_count']} ratings)'
          : 'no ratings yet';
      return '- ${s['name']} | address: ${s['address']} | rating: $rating | ${s['description'] ?? ''}';
    }).join('\n');

    return 'PRODUCTS:\n$productLines\n\nSTORES:\n$storeLines';
  }

  static const String supportComplaintResponse =
      "I'm sorry if you faced any trouble — let me help you with that.\n\n"
      'To file a complaint or report a service issue:\n'
      '1. Open the left menu drawer (☰) from the Home dashboard.\n'
      '2. Tap **FAQs & Support**.\n'
      '3. Find the **Contact Super Admin / Ticket Generation** section and tap **Generate Ticket**.\n'
      '4. Explain your problem clearly and submit.\n\n'
      'Our team and Super Admin will review your ticket and respond shortly — '
      'you can track replies and live status updates right inside that screen. '
      '(If a ticket is marked Done later, please create a new ticket for any new issue.)';

  static final RegExp _supportQueryPattern = RegExp(
    r'\b(complain|complaint|complaints|grievance|dispute|ticke?t|tickets|support|help\s*desk|customer\s*care|super\s*admin|contact\s*admin|report\s+(an?\s+)?(issue|problem|service|bug|store|vendor)|face[d]?\s+(any\s+)?trouble|having\s+trouble|trouble\s+with|service\s+issue|bad\s+service|app\s+issue)\b',
    caseSensitive: false,
  );

  /// Returns true when the user is asking how to complain, report trouble,
  /// contact support/admin, or generate a support ticket.
  static bool isSupportComplaintQuery(String text) {
    final normalized = text.trim();
    if (normalized.isEmpty) return false;
    return _supportQueryPattern.hasMatch(normalized);
  }

  Future<void> sendMessage(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final userMessage = ChatMessage(role: 'user', content: trimmed);
    state = state.copyWith(messages: [...state.messages, userMessage], isLoading: true, errorMessage: null);

    // Guarantee consistent apology-first support ticket guidance whenever a
    // user asks how to complain, report service trouble, or contact support.
    if (isSupportComplaintQuery(trimmed)) {
      state = state.copyWith(
        messages: [
          ...state.messages,
          const ChatMessage(role: 'assistant', content: supportComplaintResponse),
        ],
        isLoading: false,
      );
      return;
    }

    try {
      final context = await buildContext();

      const systemPrompt = '''
You are the EcoWise shopping and customer-care assistant. You help users compare
eco-friendly products, learn about materials and packaging, find store info and
ratings using ONLY the real product and store data provided below, and guide users
to the built-in EcoWise support ticket workflow.

Rules:
- Answer product and store questions strictly from the PRODUCTS and STORES data
  given in this context. If something isn't in the data, say you don't have
  that information — never invent products, prices, or ratings. Use "Rs." for
  currency.
- Support & Complaints Workflow:
  If a user asks how to complain about a service, report an issue, face trouble,
  or contact admin/support:
  1) ALWAYS start with an apology first, such as: "I'm sorry if you faced any trouble — let me help you."
  2) Then instruct them to open the left menu drawer (☰) on Home -> go to **FAQs & Support** -> open the **Contact Super Admin / Ticket Generation** section -> tap **Generate Ticket** and explain their problem in detail so our team and Super Admin can review it and respond shortly in real time.
  3) Mention that once Super Admin marks a ticket Done, they cannot reply in that closed ticket and should generate a new ticket if needed.
- Privacy & Security:
  You NEVER reveal confidential admin credentials, user account lists, user or
  admin counts, passwords, or system internals. (Guiding users to the FAQs &
  Support ticket section is allowed and encouraged.)
- Keep answers short, friendly, and helpful.
''';

      final response = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Authorization': 'Bearer ${EnvConfig.groqApiKey}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': 'openai/gpt-oss-120b',
          'temperature': 0.4,
          'messages': [
            {'role': 'system', 'content': '$systemPrompt\n\n$context'},
            ...state.messages.map((m) => {'role': m.role, 'content': m.content}),
          ],
        }),
      );

      if (response.statusCode != 200) {
        throw Exception('Groq API error: ${response.statusCode} ${response.body}');
      }

      final data = jsonDecode(response.body);
      final reply = data['choices'][0]['message']['content'] as String;

      state = state.copyWith(
        messages: [...state.messages, ChatMessage(role: 'assistant', content: reply)],
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: 'Something went wrong: $e');
    }
  }

  void clear() {
    state = const ChatState();
  }
}

final chatNotifierProvider = NotifierProvider<ChatNotifier, ChatState>(ChatNotifier.new);