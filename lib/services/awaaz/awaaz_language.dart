/// The three languages Awaaz listens and speaks in.
enum AwaazLanguage {
  hindi('hi', 'hi_IN', 'hi-IN', 'हिन्दी'),
  gujarati('gu', 'gu_IN', 'gu-IN', 'ગુજરાતી'),
  english('en', 'en_IN', 'en-IN', 'English');

  const AwaazLanguage(this.code, this.speechLocale, this.ttsTag, this.label);

  final String code;

  /// Android SpeechRecognizer locale id.
  final String speechLocale;

  /// BCP-47 tag for TextToSpeech.
  final String ttsTag;

  /// Shown in its own script on the language picker.
  final String label;

  static AwaazLanguage? fromCode(String? code) {
    for (final l in values) {
      if (l.code == code) return l;
    }
    return null;
  }
}
