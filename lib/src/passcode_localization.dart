class PasscodeLocalization {
  const PasscodeLocalization({
    required this.authTitle,
    required this.authSubtitle,
    required this.authError,
    required this.setupTitle,
    required this.setupConfirmTitle,
    required this.setupDescriptionTemplate,
    required this.setupMismatchError,
    required this.switchLabelTemplate,
    required this.notConfiguredMessage,
    required this.verificationFailedMessage,
  });

  final String authTitle;
  final String authSubtitle;
  final String authError;
  final String setupTitle;
  final String setupConfirmTitle;
  final String setupDescriptionTemplate;
  final String setupMismatchError;
  final String switchLabelTemplate;
  final String notConfiguredMessage;
  final String verificationFailedMessage;

  String formatSwitchLabel(int digits) =>
      switchLabelTemplate.replaceAll('@digits', '$digits');

  String formatSetupDescription(int length) =>
      setupDescriptionTemplate.replaceAll('@length', '$length');

  PasscodeLocalization copyWith({
    String? authTitle,
    String? authSubtitle,
    String? authError,
    String? setupTitle,
    String? setupConfirmTitle,
    String? setupDescriptionTemplate,
    String? setupMismatchError,
    String? switchLabelTemplate,
    String? notConfiguredMessage,
    String? verificationFailedMessage,
  }) {
    return PasscodeLocalization(
      authTitle: authTitle ?? this.authTitle,
      authSubtitle: authSubtitle ?? this.authSubtitle,
      authError: authError ?? this.authError,
      setupTitle: setupTitle ?? this.setupTitle,
      setupConfirmTitle: setupConfirmTitle ?? this.setupConfirmTitle,
      setupDescriptionTemplate:
          setupDescriptionTemplate ?? this.setupDescriptionTemplate,
      setupMismatchError: setupMismatchError ?? this.setupMismatchError,
      switchLabelTemplate: switchLabelTemplate ?? this.switchLabelTemplate,
      notConfiguredMessage: notConfiguredMessage ?? this.notConfiguredMessage,
      verificationFailedMessage:
          verificationFailedMessage ?? this.verificationFailedMessage,
    );
  }
}
