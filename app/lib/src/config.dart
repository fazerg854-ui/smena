/// Конфигурация подключения к Supabase.
///
/// Значения берутся из:
///   Project Settings → API → Project URL / anon public key.
///
/// Для сборки можно переопределить через --dart-define:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
class AppConfig {
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://wfinywudhgnxflbykded.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_M3OF9qzzGY8ru6gq_oLi1w_JY69PNvT',
  );
}
