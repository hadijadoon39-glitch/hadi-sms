import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseConfig {
  SupabaseConfig._();

  static const String supabaseUrl =
      'https://tfntmrkvtrbxsxrzahoy.supabase.co';

  static const String supabasePublishableKey =
      'sb_publishable_sJTVk4tiGIw9pN3fPnitqw_zNFr-Yto';

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> init() async {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
    );
  }
}