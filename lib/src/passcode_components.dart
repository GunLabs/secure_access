import 'package:flutter/material.dart';

class PasscodeIndicators extends StatelessWidget {
  const PasscodeIndicators({
    super.key,
    required this.length,
    required this.filled,
    required this.activeColor,
    required this.inactiveColor,
    required this.borderColor,
  });

  final int length;
  final int filled;
  final Color activeColor;
  final Color inactiveColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.center,
      children: List<Widget>.generate(length, (index) {
        final bool active = index < filled;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? activeColor : inactiveColor,
            border: active
                ? null
                : Border.all(
                    color: borderColor,
                    width: 1.5,
                  ),
          ),
        );
      }),
    );
  }
}

class NumericPasscodeKeyboard extends StatelessWidget {
  const NumericPasscodeKeyboard({
    super.key,
    required this.onDigitPressed,
    required this.onBackspacePressed,
    required this.canErase,
    this.onClear,
    required this.digitColor,
    required this.iconColor,
    required this.disabledIconColor,
    required this.clearIconColor,
  });

  final ValueChanged<int> onDigitPressed;
  final VoidCallback onBackspacePressed;
  final bool canErase;
  final VoidCallback? onClear;
  final Color digitColor;
  final Color iconColor;
  final Color disabledIconColor;
  final Color clearIconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: digitColor,
      textStyle:
          theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w500),
      shape: const CircleBorder(),
      padding: const EdgeInsets.all(16),
      minimumSize: const Size(72, 72),
    );

    Widget buildButton(String label, {VoidCallback? onTap}) {
      return TextButton(
        style: buttonStyle,
        onPressed: onTap,
        child: Text(label),
      );
    }

    Widget buildClearButton() {
      if (onClear == null) {
        return const SizedBox(width: 48, height: 48);
      }
      return IconButton(
        onPressed: onClear,
        icon: const Icon(Icons.delete_outline),
        color: clearIconColor,
        disabledColor: disabledIconColor,
        iconSize: 28,
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 32, right: 32, bottom: 32, top: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in const [
            [1, 2, 3],
            [4, 5, 6],
            [7, 8, 9],
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: row
                    .map(
                      (digit) => Expanded(
                        child: Center(
                          child: buildButton(
                            '$digit',
                            onTap: () => onDigitPressed(digit),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Center(child: buildClearButton()),
                ),
                Expanded(
                  child: Center(
                    child: buildButton('0', onTap: () => onDigitPressed(0)),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: IconButton(
                      onPressed: canErase ? onBackspacePressed : null,
                      icon: const Icon(Icons.backspace_rounded),
                      color: iconColor,
                      disabledColor: disabledIconColor,
                      iconSize: 32,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PasscodeVisuals {
  const PasscodeVisuals({
    required this.indicatorActive,
    required this.indicatorInactive,
    required this.indicatorBorder,
    required this.keyboardDigit,
    required this.keyboardIcon,
    required this.keyboardDisabledIcon,
    required this.keyboardClear,
  });

  final Color indicatorActive;
  final Color indicatorInactive;
  final Color indicatorBorder;
  final Color keyboardDigit;
  final Color keyboardIcon;
  final Color keyboardDisabledIcon;
  final Color keyboardClear;

  factory PasscodeVisuals.fromTheme(ThemeData theme) {
    final scheme = theme.colorScheme;
    return PasscodeVisuals(
      indicatorActive: scheme.primary,
      indicatorInactive: scheme.primary.withValues(alpha: 0.12),
      indicatorBorder: scheme.primary.withValues(alpha: 0.24),
      keyboardDigit: scheme.primary,
      keyboardIcon: scheme.onSurface,
      keyboardDisabledIcon: scheme.onSurface.withValues(alpha: 0.38),
      keyboardClear: scheme.onSurfaceVariant,
    );
  }
}

