class UpdateConfig {
  const UpdateConfig({
    required this.enabled,
    required this.owner,
    required this.repo,
    required this.channel,
    required this.allowedHosts,
    this.manifestAssetName = 'update_manifest.json',
    this.allowPrerelease = false,
    this.maxDownloadBytes = 400 * 1024 * 1024,
    this.timeout = const Duration(seconds: 20),
  });

  final bool enabled;
  final String owner;
  final String repo;
  final String channel;
  final Set<String> allowedHosts;
  final String manifestAssetName;
  final bool allowPrerelease;
  final int maxDownloadBytes;
  final Duration timeout;

  factory UpdateConfig.fromEnvironment() {
    const owner = String.fromEnvironment(
      'UPDATE_REPO_OWNER',
      defaultValue: 'AndRess-69',
    );
    const repo = String.fromEnvironment(
      'UPDATE_REPO_NAME',
      defaultValue: 'moto-dash-adventure',
    );
    const channel = String.fromEnvironment(
      'UPDATE_CHANNEL',
      defaultValue: 'stable',
    );
    const enabledFlag = bool.fromEnvironment(
      'UPDATE_ENABLED',
      defaultValue: true,
    );
    return UpdateConfig(
      enabled:
          enabledFlag &&
          owner.isNotEmpty &&
          repo.isNotEmpty &&
          channel != 'disabled',
      owner: owner,
      repo: repo,
      channel: channel,
      allowedHosts: const {
        'api.github.com',
        'github.com',
        'objects.githubusercontent.com',
        'github-releases.githubusercontent.com',
      },
    );
  }

  Uri get releasesApi =>
      Uri.https('api.github.com', '/repos/$owner/$repo/releases/latest');

  bool allows(Uri uri) =>
      uri.isScheme('https') &&
      uri.userInfo.isEmpty &&
      allowedHosts.contains(uri.host.toLowerCase());

  UpdateConfig copyWith({
    bool? enabled,
    String? owner,
    String? repo,
    String? channel,
    Set<String>? allowedHosts,
    String? manifestAssetName,
    bool? allowPrerelease,
    int? maxDownloadBytes,
    Duration? timeout,
  }) {
    return UpdateConfig(
      enabled: enabled ?? this.enabled,
      owner: owner ?? this.owner,
      repo: repo ?? this.repo,
      channel: channel ?? this.channel,
      allowedHosts: allowedHosts ?? this.allowedHosts,
      manifestAssetName: manifestAssetName ?? this.manifestAssetName,
      allowPrerelease: allowPrerelease ?? this.allowPrerelease,
      maxDownloadBytes: maxDownloadBytes ?? this.maxDownloadBytes,
      timeout: timeout ?? this.timeout,
    );
  }
}
