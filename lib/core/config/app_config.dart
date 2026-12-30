/// Central app configuration (RoidNet standard).
class AppConfig {
  AppConfig._();

  static const String appNameEn = 'Bill Splitter';
  static const String appNameAr = 'تقسيم الفاتورة';
  static const String packageName = 'com.azyaona.app';
  static const String versionName = '1.0.0';

  static const String privacyPolicyUrl =
      'https://roidnet.com/links/app-privacy.html';
  static const String termsOfUseUrl =
      'https://roidnet.com/links/app-terms.html';
  static const String roidnetUrl = 'https://roidnet.com/';
  static const String supportEmail = 'info@roidnet.com';
  static const String developerName = 'RoidNet';

  // Contact number is used only inside the WhatsApp link. It is never
  // shown as text anywhere in the UI, screenshots or store assets.
  static const String whatsappNumber = '+963933025098';

  static String getWhatsappUrl(String languageCode) {
    final isArabic = languageCode == 'ar';
    final appName = isArabic ? appNameAr : appNameEn;
    final message = isArabic
        ? 'السلام عليكم، أنا قادم من تطبيق ($appName) وأرغب في الاستفسار عن خدمات تطوير التطبيقات مخصصة.'
        : 'Hello, I need help with the ($appName) app.';
    final digits = whatsappNumber.replaceAll('+', '').replaceAll(' ', '');
    return 'https://wa.me/$digits?text=${Uri.encodeComponent(message)}';
  }

  static String get supportEmailUrl =>
      'mailto:$supportEmail?subject=${Uri.encodeComponent('$appNameEn support')}';
}
