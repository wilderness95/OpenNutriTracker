/// Whether this build carries a real Supabase food backend.
///
/// The original project's key is not public, so a build of this fork has none
/// unless its maintainer runs their own (docs/supabase-self-hosting.md).
/// `.env` then holds a placeholder: the template's `PROJECT_URL`, or the
/// `stub.supabase.co` CI writes. Neither can ever answer, and asking them
/// would end every search in a network error.
bool isFoodBackendConfigured({required String url, required String anonKey}) {
  if (anonKey.isEmpty || anonKey == 'ANON_KEY') return false;
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.isScheme('https')) return false;
  return uri.host.isNotEmpty && uri.host != 'stub.supabase.co';
}
