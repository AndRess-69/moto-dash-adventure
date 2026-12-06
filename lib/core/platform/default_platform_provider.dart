import 'package:moto_dash_adventure/core/platform/platform_provider.dart';

class DefaultPlatformProvider implements PlatformProvider {
  const DefaultPlatformProvider(this.current);

  @override
  final AppPlatform current;
}
