enum AppPlatform { web, windows, android }

abstract class PlatformProvider {
  AppPlatform get current;
}
