class ApiConfig {
  // Optional override: --dart-define=API_BASE_URL=<backend-url>
  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  // Deployed backend on SnapDeploy.
  static const String _productionUrl =
      'https://ai-resume-app-eae1d.containers.snapdeploy.app';

  /// Backend address.
  /// If API_BASE_URL is passed, that wins. Otherwise the deployed backend is used.
  static String get baseUrl {
    if (_definedBaseUrl.isNotEmpty) return _definedBaseUrl;
    return _productionUrl;
  }

  static Uri _resolve(String path) {
    if (baseUrl.isEmpty) {
      throw StateError(
        'API_BASE_URL is not configured. Release builds need '
        '--dart-define=API_BASE_URL=<backend-url>.',
      );
    }

    final uri = Uri.parse(baseUrl);
    if ((uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
      throw StateError('API_BASE_URL must be an absolute HTTP or HTTPS URL.');
    }

    return uri.resolve(path);
  }

  static Uri get resumeScreenEndpoint => _resolve('/api/resumes/screen');

  static Uri get resumeEmbeddingEndpoint => _resolve('/api/resumes/embed');

  static Uri jobEmbeddingEndpoint(String jobId) =>
      _resolve('/api/jobs/${Uri.encodeComponent(jobId)}/embed');

  static Uri jobMatchesEndpoint(String jobId) =>
      _resolve('/api/jobs/${Uri.encodeComponent(jobId)}/matches')
          .replace(queryParameters: {'limit': '100'});

  // background=true: the server answers at once and keeps matching.
  static Uri jobMatchEndpoint(String jobId) =>
      _resolve('/api/jobs/${Uri.encodeComponent(jobId)}/match')
          .replace(queryParameters: {'background': 'true'});

  static Uri candidateResumeEndpoint(String uid) =>
      _resolve('/api/candidates/${Uri.encodeComponent(uid)}/resume');

  // The signed-in candidate's own profile and job-match results.
  static Uri get myInsightsEndpoint => _resolve('/api/candidates/me/insights');

  static Uri get generateOfferEndpoint => _resolve('/api/offers/generate');

  static Uri sendOfferEndpoint(String offerId) =>
      _resolve('/api/offers/${Uri.encodeComponent(offerId)}/approve-and-send');

  static Uri get profileImageEndpoint => _resolve('/api/profile/image');
}