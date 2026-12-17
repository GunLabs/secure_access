# secure_access

Passcode setup and biometric authentication flow utilities for Flutter apps, including ready-to-use passcode setup and verification UI.

## Features

- Passcode setup and verification UI components
- Biometric integration (Face ID / Touch ID / fingerprint)
- Custom passcode input form components
- Localization support
- `SecureAccessManager` singleton for authentication state
- Passcode persistence backed by `SharedPreferences`

## Installation

```yaml
dependencies:
  secure_access:
    git:
      url: https://github.com/GunLabs/secure_access.git
      ref: v0.1.0
```

## Usage

```dart
import 'package:secure_access/secure_access.dart';

final manager = SecureAccessManager.instance;
final hasPasscode = await manager.hasPasscode();
```

## Dependencies

- `shared_preferences` — passcode configuration storage
- `local_auth` — biometric APIs
- `flutter_secure_storage` — secure storage integration

## Platform support

| Platform | Biometrics |
|---|---|
| iOS | Face ID / Touch ID |
| macOS | Touch ID |
| Android | Fingerprint / face recognition |

## Development

```bash
flutter pub get
flutter analyze --no-pub
flutter test
```

## License

MIT. See [LICENSE](LICENSE).
